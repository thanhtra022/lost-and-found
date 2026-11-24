from types import SimpleNamespace
from unittest.mock import Mock, patch

import pytest
from fastapi.testclient import TestClient

from app.core.errors import ConflictException, NotFoundException
from app.main import app
from app.models.post import PostStatus
from app.models.post_report import ReportStatus
from app.models.user import UserRole
from app.schemas.post import HandleReportRequest
from app.services.admin_report_service import AUTO_HIDE_REASON, AdminReportService

client = TestClient(app)


def test_admin_reports_requires_auth():
    res_list = client.get("/api/v1/admin/reports")
    assert res_list.status_code == 401

    res_handle = client.patch("/api/v1/admin/reports/1/handle", json={"action": "dismiss"})
    assert res_handle.status_code == 401


def test_admin_reports_forbids_student():
    from app.deps import get_current_user

    student = SimpleNamespace(id=2, role=UserRole.STUDENT, is_active=True)
    app.dependency_overrides[get_current_user] = lambda: student
    try:
        res_list = client.get("/api/v1/admin/reports")
        assert res_list.status_code == 403

        res_handle = client.patch("/api/v1/admin/reports/1/handle", json={"action": "dismiss"})
        assert res_handle.status_code == 403
    finally:
        app.dependency_overrides.clear()


def test_handle_report_not_found():
    db = Mock()
    db.scalar.return_value = None

    with pytest.raises(NotFoundException):
        AdminReportService.handle_report(db, report_id=999, req=HandleReportRequest(action="dismiss"))


def test_handle_report_already_handled():
    db = Mock()
    db.scalar.return_value = SimpleNamespace(id=1, post_id=10, user_id=2, status=ReportStatus.REVIEWED)

    with pytest.raises(ConflictException):
        AdminReportService.handle_report(db, report_id=1, req=HandleReportRequest(action="dismiss"))


def test_handle_report_dismiss_restores_auto_hidden_post():
    db = Mock()
    report = SimpleNamespace(id=1, post_id=10, user_id=3, status=ReportStatus.OPEN)
    post = SimpleNamespace(
        id=10,
        user_id=2,
        title="Ví da đen",
        status=PostStatus.PENDING,
        report_count=3,
        reject_reason=AUTO_HIDE_REASON,
    )
    # First scalar -> report, second scalar -> post, third scalar -> remaining_open count
    db.scalar.side_effect = [report, post, 0]

    res = AdminReportService.handle_report(db, report_id=1, req=HandleReportRequest(action="dismiss"))

    assert res["message"] == "Đã bỏ qua báo cáo vi phạm"
    assert report.status == ReportStatus.DISMISSED
    assert post.report_count == 2
    assert post.status == PostStatus.APPROVED
    assert post.reject_reason is None
    db.commit.assert_called_once()


def test_handle_report_hide_post_notifies_author_and_reporters():
    db = Mock()
    report1 = SimpleNamespace(id=1, post_id=10, user_id=3, status=ReportStatus.OPEN)
    report2 = SimpleNamespace(id=2, post_id=10, user_id=4, status=ReportStatus.OPEN)
    post = SimpleNamespace(
        id=10,
        user_id=2,
        title="Tin spam quảng cáo",
        status=PostStatus.APPROVED,
        report_count=2,
        reject_reason=None,
    )
    db.scalar.side_effect = [report1, post]
    db.scalars.return_value.all.return_value = [report1, report2]

    with patch("app.services.admin_report_service.NotificationService.create") as mock_notify:
        res = AdminReportService.handle_report(
            db,
            report_id=1,
            req=HandleReportRequest(action="hide_post", reason="Nội dung spam"),
        )

    assert "Đã ẩn bài viết" in res["message"]
    assert report1.status == ReportStatus.REVIEWED
    assert report2.status == ReportStatus.REVIEWED
    assert post.status == PostStatus.REJECTED
    assert post.reject_reason == "Nội dung spam"
    # 1 notification for author + 2 notifications for reporters
    assert mock_notify.call_count == 3
    db.commit.assert_called_once()


def test_handle_report_delete_post():
    db = Mock()
    report = SimpleNamespace(id=1, post_id=10, user_id=3, status=ReportStatus.OPEN)
    post = SimpleNamespace(
        id=10,
        user_id=2,
        title="Tin lừa đảo",
        status=PostStatus.APPROVED,
        report_count=1,
        reject_reason=None,
    )
    db.scalar.side_effect = [report, post]
    db.scalars.return_value.all.return_value = [report]

    with patch("app.services.admin_report_service.NotificationService.create") as mock_notify:
        res = AdminReportService.handle_report(
            db,
            report_id=1,
            req=HandleReportRequest(action="delete_post", reason="Lừa đảo sinh viên"),
        )

    assert "Đã xóa bài viết" in res["message"]
    assert mock_notify.call_count == 2
    db.delete.assert_called_once_with(post)
    db.commit.assert_called_once()


def test_comment_reports_requires_auth_and_admin():
    res_list = client.get("/api/v1/admin/comment-reports")
    assert res_list.status_code == 401

    res_report = client.post("/api/v1/posts/1/comments/1/report", json={"reason": "spam"})
    assert res_report.status_code == 401


def test_handle_comment_report_dismiss_and_delete():
    from app.schemas.post import HandleCommentReportRequest

    db = Mock()
    report = SimpleNamespace(id=5, comment_id=20, user_id=3, status=ReportStatus.OPEN)
    db.scalar.return_value = report

    res = AdminReportService.handle_comment_report(
        db, report_id=5, req=HandleCommentReportRequest(action="dismiss")
    )
    assert res["message"] == "Đã bỏ qua báo cáo bình luận"
    assert report.status == ReportStatus.DISMISSED

    report2 = SimpleNamespace(id=6, comment_id=21, user_id=3, status=ReportStatus.OPEN)
    comment = SimpleNamespace(id=21, post_id=10, user_id=2, content="Bình luận spam")
    db2 = Mock()
    db2.scalar.side_effect = [report2, comment]
    db2.scalars.return_value.all.return_value = [report2]

    with patch("app.services.admin_report_service.NotificationService.create") as mock_notify:
        res2 = AdminReportService.handle_comment_report(
            db2, report_id=6, req=HandleCommentReportRequest(action="delete_comment", reason="Spam")
        )
    assert "Đã xóa bình luận" in res2["message"]
    assert mock_notify.call_count == 2
    db2.delete.assert_called_once_with(comment)
    db2.commit.assert_called_once()
