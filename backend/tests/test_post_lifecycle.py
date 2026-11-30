from datetime import UTC, datetime
from types import SimpleNamespace
from unittest.mock import Mock, patch

import pytest
from fastapi.testclient import TestClient

from app.core.errors import ConflictException, ForbiddenException
from app.main import app
from app.models.post import PostStatus
from app.models.user import UserRole
from app.services.post_lifecycle_service import PostLifecycleService
from app.services.post_service import PostService

client = TestClient(app)


def test_lifecycle_endpoints_require_admin():
    assert client.get("/api/v1/admin/posts/lifecycle").status_code == 401
    assert client.post("/api/v1/admin/posts/archive-stale").status_code == 401
    assert client.post("/api/v1/admin/posts/purge-expired").status_code == 401

    from app.deps import get_current_user

    student = SimpleNamespace(id=2, role=UserRole.STUDENT, is_active=True)
    app.dependency_overrides[get_current_user] = lambda: student
    try:
        assert client.get("/api/v1/admin/posts/lifecycle").status_code == 403
        assert client.post("/api/v1/admin/posts/archive-stale").status_code == 403
        assert client.post("/api/v1/admin/posts/purge-expired").status_code == 403
    finally:
        app.dependency_overrides.clear()


def test_archive_stale_posts_sets_archived_and_notifies():
    db = Mock()
    stale_post = SimpleNamespace(id=11, user_id=5, title="Chìa khóa xe", status=PostStatus.APPROVED, archived_at=None)
    db.scalars.return_value.all.return_value = [stale_post]

    with patch("app.services.post_lifecycle_service.NotificationService.create") as mock_notify:
        res = PostLifecycleService.archive_stale_posts(db, lost_days=30, found_days=90)

    assert res["archived_count"] == 1
    assert stale_post.status == PostStatus.ARCHIVED
    assert stale_post.archived_at is not None
    mock_notify.assert_called_once()
    db.commit.assert_called_once()


def test_purge_expired_posts_deletes_cloudinary_and_post():
    db = Mock()
    img1 = SimpleNamespace(public_id="lostfound/users/5/img1")
    img2 = SimpleNamespace(public_id="lostfound/users/5/img2")
    expired_post = SimpleNamespace(id=12, images=[img1, img2], status=PostStatus.ARCHIVED)
    db.scalars.return_value.unique.return_value.all.return_value = [expired_post]

    with patch("app.services.post_lifecycle_service.CloudinaryService.destroy_best_effort", return_value=True) as mock_del:
        res = PostLifecycleService.purge_expired_posts(db, purge_days=180)

    assert res["purged_posts"] == 1
    assert res["deleted_images"] == 2
    assert mock_del.call_count == 2
    db.delete.assert_called_once_with(expired_post)
    db.commit.assert_called_once()


def test_reopen_post_permissions_and_state():
    db = Mock()
    owner = SimpleNamespace(id=10, role=UserRole.STUDENT)
    other = SimpleNamespace(id=99, role=UserRole.STUDENT)
    post = SimpleNamespace(id=77, user_id=10, status=PostStatus.APPROVED, archived_at=None, bumped_at=None)

    db.scalar.return_value = post
    with pytest.raises(ForbiddenException):
        PostService.reopen_post(db, post_id=77, current_user=other)

    with pytest.raises(ConflictException):
        PostService.reopen_post(db, post_id=77, current_user=owner)

    post.status = PostStatus.ARCHIVED
    post.archived_at = datetime.now(UTC)
    db.scalars.return_value.unique.return_value.one.return_value = SimpleNamespace(
        id=77,
        user_id=10,
        type="lost",
        title="Ví",
        description="Mô tả",
        event_time=datetime.now(UTC),
        storage_note=None,
        contact_phone=None,
        status=PostStatus.APPROVED,
        report_count=0,
        bumped_at=datetime.now(UTC),
        created_at=datetime.now(UTC),
        updated_at=datetime.now(UTC),
        category=SimpleNamespace(id=1, name="Ví", icon="wallet", created_at=datetime.now(UTC)),
        location=SimpleNamespace(id=1, name="Tòa A", description=None, created_at=datetime.now(UTC)),
        author=SimpleNamespace(id=10, full_name="An", avatar_url=None, reputation_score=0, is_active=True),
        images=[],
        secret_details=None,
    )

    res = PostService.reopen_post(db, post_id=77, current_user=owner)
    assert post.status == PostStatus.APPROVED
    assert post.archived_at is None
    assert res.status == PostStatus.APPROVED
    db.commit.assert_called_once()
