from datetime import UTC, datetime, timedelta

from sqlalchemy import and_, func, or_, select
from sqlalchemy.orm import Session, joinedload

from app.models.post import Post, PostStatus, PostType
from app.services.cloudinary_service import CloudinaryService
from app.services.notification_service import NotificationService


class PostLifecycleService:
    """Quản lý vòng đời tin đăng: Bước 1 lưu trữ mềm (archived), Bước 2 xóa cứng + dọn ảnh Cloudinary."""

    @staticmethod
    def _stale_condition(now: datetime, lost_days: int, found_days: int):
        lost_cutoff = now - timedelta(days=lost_days)
        found_cutoff = now - timedelta(days=found_days)
        activity_ts = func.coalesce(Post.bumped_at, Post.created_at)
        return and_(
            Post.status == PostStatus.APPROVED,
            or_(
                and_(Post.type == PostType.LOST, activity_ts < lost_cutoff),
                and_(Post.type == PostType.FOUND, activity_ts < found_cutoff),
            ),
        )

    @staticmethod
    def _purge_condition(now: datetime, purge_days: int):
        purge_cutoff = now - timedelta(days=purge_days)
        ref_ts = func.coalesce(Post.archived_at, Post.updated_at, Post.created_at)
        return and_(
            Post.status.in_([PostStatus.ARCHIVED, PostStatus.CLOSED, PostStatus.REJECTED]),
            ref_ts < purge_cutoff,
        )

    @staticmethod
    def get_stats(
        db: Session,
        lost_days: int = 30,
        found_days: int = 90,
        purge_days: int = 180,
    ) -> dict[str, int]:
        now = datetime.now(UTC)
        archivable = db.scalar(select(func.count(Post.id)).where(PostLifecycleService._stale_condition(now, lost_days, found_days))) or 0
        archived_total = db.scalar(select(func.count(Post.id)).where(Post.status == PostStatus.ARCHIVED)) or 0
        purgeable = db.scalar(select(func.count(Post.id)).where(PostLifecycleService._purge_condition(now, purge_days))) or 0
        return {
            "archivable_count": archivable,
            "archived_total": archived_total,
            "purgeable_count": purgeable,
        }

    @staticmethod
    def archive_stale_posts(
        db: Session,
        lost_days: int = 30,
        found_days: int = 90,
    ) -> dict[str, int | str]:
        now = datetime.now(UTC)
        stale_posts = db.scalars(
            select(Post).where(PostLifecycleService._stale_condition(now, lost_days, found_days))
        ).all()

        for post in stale_posts:
            post.status = PostStatus.ARCHIVED
            post.archived_at = now
            NotificationService.create(
                db,
                user_id=post.user_id,
                type="post_archived",
                title="Bài đăng đã được chuyển sang Lưu trữ",
                body=(
                    f"Bài '{post.title}' đã tạm ẩn khỏi bảng tin do quá hạn. "
                    "Nếu vẫn chưa tìm thấy/trao trả, bạn có thể vào 'Tin của tôi' để Mở lại tin."
                ),
                data={"post_id": post.id},
            )

        db.commit()
        count = len(stale_posts)
        return {
            "archived_count": count,
            "message": f"Đã lưu trữ {count} bài viết quá hạn" if count > 0 else "Không có bài viết quá hạn cần lưu trữ",
        }

    @staticmethod
    def purge_expired_posts(
        db: Session,
        purge_days: int = 180,
    ) -> dict[str, int | str]:
        now = datetime.now(UTC)
        expired_posts = db.scalars(
            select(Post)
            .options(joinedload(Post.images))
            .where(PostLifecycleService._purge_condition(now, purge_days))
        ).unique().all()

        deleted_images = 0
        for post in expired_posts:
            for img in post.images:
                if CloudinaryService.destroy_best_effort(img.public_id):
                    deleted_images += 1
            db.delete(post)

        db.commit()
        count = len(expired_posts)
        return {
            "purged_posts": count,
            "deleted_images": deleted_images,
            "message": (
                f"Đã xóa vĩnh viễn {count} bài viết cũ và dọn {deleted_images} ảnh Cloudinary"
                if count > 0
                else "Không có bài viết cũ quá hạn cần xóa vĩnh viễn"
            ),
        }
