from sqlalchemy import func, select
from sqlalchemy.orm import Session, joinedload

from app.core.errors import ConflictException, NotFoundException
from app.models.comment_report import CommentReport
from app.models.post import Post, PostStatus
from app.models.post_comment import PostComment
from app.models.post_report import PostReport, ReportStatus
from app.schemas.post import (
    AdminCommentReportItemResponse,
    AdminReportItemResponse,
    HandleCommentReportRequest,
    HandleReportRequest,
    PaginatedAdminCommentReportsResponse,
    PaginatedAdminReportsResponse,
)
from app.services.notification_service import NotificationService

AUTO_HIDE_REASON = "Bài viết bị tạm ẩn do nhận nhiều báo cáo vi phạm từ người dùng"


class AdminReportService:
    """Nghiệp vụ quản lý và xử lý báo cáo vi phạm bài đăng dành cho Admin."""

    @staticmethod
    def list_reports(
        db: Session,
        status: ReportStatus | None = None,
        page: int = 1,
        limit: int = 20,
    ) -> PaginatedAdminReportsResponse:
        base_query = select(PostReport)
        count_query = select(func.count(PostReport.id))

        if status is not None:
            base_query = base_query.where(PostReport.status == status)
            count_query = count_query.where(PostReport.status == status)

        total = db.scalar(count_query) or 0
        open_count = db.scalar(select(func.count(PostReport.id)).where(PostReport.status == ReportStatus.OPEN)) or 0

        query = (
            base_query.options(
                joinedload(PostReport.post).joinedload(Post.author),
                joinedload(PostReport.post).selectinload(Post.images),
                joinedload(PostReport.reporter),
            )
            .order_by(PostReport.created_at.desc())
            .offset((page - 1) * limit)
            .limit(limit)
        )

        reports = db.scalars(query).unique().all()
        return PaginatedAdminReportsResponse(
            items=[AdminReportItemResponse.model_validate(r) for r in reports],
            page=page,
            limit=limit,
            total=total,
            open_count=open_count,
        )

    @staticmethod
    def handle_report(
        db: Session,
        report_id: int,
        req: HandleReportRequest,
    ) -> dict[str, str]:
        report = db.scalar(
            select(PostReport)
            .where(PostReport.id == report_id)
            .with_for_update()
        )
        if report is None:
            raise NotFoundException(code="REPORT_NOT_FOUND", message="Không tìm thấy báo cáo vi phạm")

        if report.status != ReportStatus.OPEN:
            raise ConflictException(
                code="REPORT_ALREADY_HANDLED",
                message="Báo cáo này đã được xử lý trước đó",
            )

        post = db.scalar(
            select(Post)
            .where(Post.id == report.post_id)
            .with_for_update()
        )
        if post is None:
            raise NotFoundException(code="POST_NOT_FOUND", message="Không tìm thấy bài viết liên quan")

        if req.action == "dismiss":
            report.status = ReportStatus.DISMISSED
            post.report_count = max(0, (post.report_count or 0) - 1)

            remaining_open = (
                db.scalar(
                    select(func.count(PostReport.id)).where(
                        PostReport.post_id == post.id,
                        PostReport.id != report.id,
                        PostReport.status == ReportStatus.OPEN,
                    )
                )
                or 0
            )
            if (
                remaining_open == 0
                and post.report_count < 3
                and post.status == PostStatus.PENDING
                and post.reject_reason == AUTO_HIDE_REASON
            ):
                post.status = PostStatus.APPROVED
                post.reject_reason = None

            db.commit()
            return {"message": "Đã bỏ qua báo cáo vi phạm"}

        if req.action == "hide_post":
            reason = (req.reason or "").strip() or "Bài viết vi phạm quy định cộng đồng"

            open_reports = db.scalars(
                select(PostReport)
                .where(PostReport.post_id == post.id, PostReport.status == ReportStatus.OPEN)
                .with_for_update()
            ).all()
            reporter_ids = {r.user_id for r in open_reports}
            for r in open_reports:
                r.status = ReportStatus.REVIEWED

            post.status = PostStatus.REJECTED
            post.reject_reason = reason

            NotificationService.create(
                db,
                user_id=post.user_id,
                type="post_rejected",
                title="Bài đăng bị ẩn do vi phạm",
                body=f"Bài đăng '{post.title}' đã bị ẩn bởi quản trị viên: {reason}",
                data={"post_id": post.id},
            )
            for reporter_id in reporter_ids:
                if reporter_id != post.user_id:
                    NotificationService.create(
                        db,
                        user_id=reporter_id,
                        type="report_resolved",
                        title="Báo cáo vi phạm đã được xử lý",
                        body=f"Cảm ơn bạn! Bài đăng '{post.title}' đã được quản trị viên xem xét và xử lý.",
                        data={"post_id": post.id},
                    )

            db.commit()
            return {"message": "Đã ẩn bài viết vi phạm và đánh dấu đã xử lý"}

        # action == "delete_post"
        reason = (req.reason or "").strip() or "Vi phạm nghiêm trọng quy định cộng đồng"
        post_title = post.title
        post_user_id = post.user_id

        open_reports = db.scalars(
            select(PostReport).where(PostReport.post_id == post.id, PostReport.status == ReportStatus.OPEN)
        ).all()
        reporter_ids = {r.user_id for r in open_reports}

        NotificationService.create(
            db,
            user_id=post_user_id,
            type="post_rejected",
            title="Bài đăng bị xóa do vi phạm",
            body=f"Bài đăng '{post_title}' đã bị xóa bởi quản trị viên: {reason}",
            data={},
        )
        for reporter_id in reporter_ids:
            if reporter_id != post_user_id:
                NotificationService.create(
                    db,
                    user_id=reporter_id,
                    type="report_resolved",
                    title="Báo cáo vi phạm đã được xử lý",
                    body=f"Bài đăng '{post_title}' bạn báo cáo đã bị xóa do vi phạm quy định.",
                    data={},
                )

        db.delete(post)
        db.commit()
        return {"message": "Đã xóa bài viết vi phạm thành công"}

    @staticmethod
    def list_comment_reports(
        db: Session,
        status: ReportStatus | None = None,
        page: int = 1,
        limit: int = 20,
    ) -> PaginatedAdminCommentReportsResponse:
        base_query = select(CommentReport)
        count_query = select(func.count(CommentReport.id))

        if status is not None:
            base_query = base_query.where(CommentReport.status == status)
            count_query = count_query.where(CommentReport.status == status)

        total = db.scalar(count_query) or 0
        open_count = (
            db.scalar(select(func.count(CommentReport.id)).where(CommentReport.status == ReportStatus.OPEN)) or 0
        )

        query = (
            base_query.options(
                joinedload(CommentReport.comment).joinedload(PostComment.user),
                joinedload(CommentReport.reporter),
            )
            .order_by(CommentReport.created_at.desc())
            .offset((page - 1) * limit)
            .limit(limit)
        )

        reports = db.scalars(query).unique().all()
        return PaginatedAdminCommentReportsResponse(
            items=[AdminCommentReportItemResponse.model_validate(r) for r in reports],
            page=page,
            limit=limit,
            total=total,
            open_count=open_count,
        )

    @staticmethod
    def handle_comment_report(
        db: Session,
        report_id: int,
        req: HandleCommentReportRequest,
    ) -> dict[str, str]:
        report = db.scalar(
            select(CommentReport)
            .where(CommentReport.id == report_id)
            .with_for_update()
        )
        if report is None:
            raise NotFoundException(code="REPORT_NOT_FOUND", message="Không tìm thấy báo cáo bình luận")

        if report.status != ReportStatus.OPEN:
            raise ConflictException(
                code="REPORT_ALREADY_HANDLED",
                message="Báo cáo này đã được xử lý trước đó",
            )

        if req.action == "dismiss":
            report.status = ReportStatus.DISMISSED
            db.commit()
            return {"message": "Đã bỏ qua báo cáo bình luận"}

        comment = db.scalar(
            select(PostComment).where(PostComment.id == report.comment_id).with_for_update()
        )
        if comment is None:
            raise NotFoundException(code="COMMENT_NOT_FOUND", message="Không tìm thấy bình luận liên quan")

        reason = (req.reason or "").strip() or "Bình luận vi phạm quy định cộng đồng"
        comment_author_id = comment.user_id
        post_id = comment.post_id
        snippet = comment.content[:60]

        open_reports = db.scalars(
            select(CommentReport).where(
                CommentReport.comment_id == comment.id,
                CommentReport.status == ReportStatus.OPEN,
            )
        ).all()
        reporter_ids = {r.user_id for r in open_reports}

        NotificationService.create(
            db,
            user_id=comment_author_id,
            type="comment_deleted",
            title="Bình luận bị xóa do vi phạm",
            body=f"Bình luận '{snippet}' của bạn đã bị xóa: {reason}",
            data={"post_id": post_id},
        )
        for reporter_id in reporter_ids:
            if reporter_id != comment_author_id:
                NotificationService.create(
                    db,
                    user_id=reporter_id,
                    type="report_resolved",
                    title="Báo cáo bình luận đã được xử lý",
                    body="Cảm ơn bạn! Bình luận vi phạm bạn báo cáo đã được quản trị viên xóa.",
                    data={"post_id": post_id},
                )

        db.delete(comment)
        db.commit()
        return {"message": "Đã xóa bình luận vi phạm thành công"}

    @staticmethod
    def delete_handled_post_report(
        db: Session,
        report_id: int,
    ) -> dict[str, str]:
        report = db.scalar(
            select(PostReport)
            .where(PostReport.id == report_id)
            .with_for_update()
        )
        if report is None:
            raise NotFoundException(
                code="REPORT_NOT_FOUND",
                message="Không tìm thấy báo cáo bài viết",
            )

        # Chỉ chặn xóa khi đang chờ xử lý; cho phép xóa cả "reviewed" (Đã bị ẩn) và "dismissed" (Đã bỏ qua)
        if report.status == ReportStatus.OPEN:
            raise ConflictException(
                code="REPORT_STILL_OPEN",
                message="Chỉ có thể xóa báo cáo đã xử lý hoặc đã bỏ qua",
            )

        if report.status == ReportStatus.REVIEWED:
            post = db.scalar(select(Post).where(Post.id == report.post_id).with_for_update())
            if post is not None and post.status == PostStatus.REJECTED:
                raise ConflictException(
                    code="POST_STILL_HIDDEN",
                    message="Bài viết đang bị ẩn. Hãy hiện lại bài viết trước khi xóa khỏi mục",
                )
            if post is not None:
                post.report_count = max(0, (post.report_count or 0) - 1)

        db.delete(report)
        db.commit()
        return {"message": "Đã xóa mục báo cáo bài viết khỏi danh sách"}


    @staticmethod
    def delete_handled_comment_report(
        db: Session,
        report_id: int,
    ) -> dict[str, str]:
        report = db.scalar(
            select(CommentReport)
            .where(CommentReport.id == report_id)
            .with_for_update()
        )
        if report is None:
            raise NotFoundException(
                code="COMMENT_REPORT_NOT_FOUND",
                message="Không tìm thấy báo cáo bình luận",
            )

        if report.status == ReportStatus.OPEN:
            raise ConflictException(
                code="COMMENT_REPORT_STILL_OPEN",
                message="Chỉ có thể xóa báo cáo bình luận đã xử lý hoặc đã bỏ qua",
            )

        db.delete(report)
        db.commit()
        return {"message": "Đã xóa mục báo cáo bình luận"}

    @staticmethod
    def restore_post(db: Session, post_id: int) -> dict[str, str]:
        post = db.scalar(
            select(Post).where(Post.id == post_id).with_for_update()
        )
        if post is None:
            raise NotFoundException(
                code="POST_NOT_FOUND",
                message="Không tìm thấy bài viết",
            )

        if post.status != PostStatus.REJECTED:
            raise ConflictException(
                code="POST_NOT_HIDDEN",
                message="Bài viết không ở trạng thái đã bị ẩn",
            )

        post.status = PostStatus.APPROVED
        post.reject_reason = None
        db.commit()

        return {"message": "Đã hiện lại bài viết"}
