from datetime import UTC, datetime

from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session, joinedload, selectinload

from app.core.errors import (
    BadRequestException,
    ConflictException,
    ForbiddenException,
    NotFoundException,
)
from app.models.category import Category
from app.models.claim_request import ClaimRequest, ClaimStatus
from app.models.comment_report import CommentReport
from app.models.location import Location
from app.models.post import Post, PostStatus, PostType
from app.models.post_bookmark import PostBookmark
from app.models.post_comment import PostComment
from app.models.post_image import PostImage
from app.models.post_report import PostReport, ReportStatus
from app.models.user import User, UserRole
from app.schemas.post import (
    CommentResponse,
    CreateCommentRequest,
    CreatePostRequest,
    PaginatedPostsResponse,
    PostDetailResponse,
    PostListItemResponse,
    ReportPostRequest,
    UpdatePostRequest,
)
from app.services.notification_service import NotificationService


class PostService:
    @staticmethod
    def create_post(db: Session, req: CreatePostRequest, current_user: User) -> PostDetailResponse:
        if req.type == PostType.FOUND and not req.images:
            raise BadRequestException(
                code ="FOUND_POST_REQUIRES_IMAGES",
                message="Bài đăng loại tìm thấy cần có ít nhất một hình ảnh"
            )
        if not db.get(Category, req.category_id):
            raise NotFoundException(code="CATEGORY_NOT_FOUND", message="Danh mục không tồn tại")

        if not db.get(Location, req.location_id):
            raise NotFoundException(code="LOCATION_NOT_FOUND", message="Địa điểm không tồn tại")

        post = Post(
            user_id=current_user.id,
            type=req.type,
            title=req.title.strip(),
            description=req.description.strip(),
            category_id=req.category_id,
            location_id=req.location_id,
            event_time=req.event_time,
            storage_note=req.storage_note,
            contact_phone=req.contact_phone,
            secret_details=req.secret_details,
            status=PostStatus.PENDING,
            images=[
                PostImage(
                    url=image.url,
                    public_id=image.public_id,
                    sort_order=image.sort_order,
                )
                for image in req.images
            ],
        )

        db.add(post)
        db.commit()

        query = (
            select(Post)
            .options(
                joinedload(Post.category),
                joinedload(Post.location),
                joinedload(Post.author),
                joinedload(Post.images),
            )
            .where(Post.id == post.id)
        )
        created_post = db.scalars(query).unique().one()

        return PostDetailResponse.model_validate(created_post).model_copy(
            update={
                "is_owner": True,
                "secret_details": created_post.secret_details,
            }
        )

    @staticmethod
    def get_public_posts(
        db: Session,
        post_type: PostType | None = None,
        category_id: int | None = None,
        location_id: int | None = None,
        q: str | None = None,
        page: int = 1,
        limit: int = 20,
    ) -> PaginatedPostsResponse:
        limit = min(max(1, limit), 50)
        page = max(1, page)
        offset = (page - 1) * limit

        query = (
            select(Post)
            .options(
                joinedload(Post.category),
                joinedload(Post.location),
                joinedload(Post.author),
                selectinload(Post.images),
            )
            .where(Post.status.in_([PostStatus.APPROVED, PostStatus.HANDOVER_PENDING]))
        )

        if post_type:
            query = query.where(Post.type == post_type)
        if category_id:
            query = query.where(Post.category_id == category_id)
        if location_id:
            query = query.where(Post.location_id == location_id)
        if q:
            search_term = f"%{q.strip()}%"
            query = query.where(or_(Post.title.ilike(search_term), Post.description.ilike(search_term)))

        count_subquery = query.with_only_columns(func.count(Post.id)).order_by(None)
        total = db.scalar(count_subquery) or 0

        sort_expr = func.coalesce(Post.bumped_at, Post.created_at).desc()
        items_query = query.order_by(sort_expr).offset(offset).limit(limit)

        posts = db.scalars(items_query).unique().all()

        return PaginatedPostsResponse(
            items=[PostListItemResponse.model_validate(p) for p in posts],
            page=page,
            limit=limit,
            total=total,
        )

    @staticmethod
    def get_post_detail(
        db: Session,
        post_id: int,
        current_user: User | None = None,
    ) -> PostDetailResponse:
        query = (
            select(Post)
            .options(
                joinedload(Post.category),
                joinedload(Post.location),
                joinedload(Post.author),
                joinedload(Post.images),
            )
            .where(Post.id == post_id)
        )
        post = db.scalar(query)
        if not post:
            raise NotFoundException(code="POST_NOT_FOUND", message="Không tìm thấy bài viết")

        is_owner = current_user is not None and post.user_id == current_user.id
        is_admin = current_user is not None and current_user.role == UserRole.ADMIN

        if post.status not in (PostStatus.APPROVED, PostStatus.RESOLVED, PostStatus.HANDOVER_PENDING):
            if not is_owner and not is_admin:
                raise ForbiddenException(
                    code="FORBIDDEN",
                    message="Bạn không có quyền xem bài viết này",
                )

        visible_secret_details = post.secret_details if (is_owner or is_admin) else None

        is_bookmarked = False
        has_claimed = False
        has_reported = False
        my_claim_status = None
        if current_user is not None:
            bookmark_exists = db.scalar(
                select(PostBookmark.id).where(
                    PostBookmark.user_id == current_user.id,
                    PostBookmark.post_id == post.id,
                )
            )
            is_bookmarked = bookmark_exists is not None

            report_exists = db.scalar(
                select(PostReport.id).where(
                    PostReport.user_id == current_user.id,
                    PostReport.post_id == post.id,
                )
            )
            has_reported = report_exists is not None

            existing_claim = db.scalar(
                select(ClaimRequest).where(
                    ClaimRequest.post_id == post.id,
                    ClaimRequest.claimant_id == current_user.id,
                    ClaimRequest.status.in_([ClaimStatus.PENDING, ClaimStatus.ACCEPTED]),
                )
            )
            if existing_claim:
                has_claimed = True
                my_claim_status = existing_claim.status.value

        detail = PostDetailResponse(
            id=post.id,
            user_id=post.user_id,
            type=post.type,
            title=post.title,
            description=post.description,
            event_time=post.event_time,
            storage_note=post.storage_note,
            contact_phone=post.contact_phone,
            status=post.status,
            report_count=post.report_count or 0,
            bumped_at=post.bumped_at,
            created_at=post.created_at,
            updated_at=post.updated_at,
            category=post.category,
            location=post.location,
            author=post.author,
            images=post.images,
            secret_details=visible_secret_details,
            is_owner=is_owner,
            is_bookmarked=is_bookmarked,
            has_claimed=has_claimed,
            has_reported=has_reported,
            my_claim_status=my_claim_status,
            reject_reason=post.reject_reason if (is_owner or is_admin) else None,
        )

        return detail

    @staticmethod
    def toggle_bookmark(db: Session, post_id: int, current_user: User) -> bool:
        post = db.scalar(select(Post).where(Post.id == post_id))
        if not post:
            raise NotFoundException(code="NOT_FOUND", message="Không tìm thấy bài viết")

        bookmark = db.scalar(
            select(PostBookmark).where(
                PostBookmark.user_id == current_user.id,
                PostBookmark.post_id == post_id,
            )
        )
        if bookmark:
            db.delete(bookmark)
            db.commit()
            return False
        else:
            new_bookmark = PostBookmark(user_id=current_user.id, post_id=post_id)
            db.add(new_bookmark)
            db.commit()
            return True

    @staticmethod
    def get_my_bookmarks(
        db: Session,
        current_user: User,
        page: int = 1,
        limit: int = 20,
    ) -> PaginatedPostsResponse:
        offset = (page - 1) * limit

        total = db.scalar(select(func.count(PostBookmark.id)).where(PostBookmark.user_id == current_user.id)) or 0

        query = (
            select(Post)
            .join(PostBookmark, PostBookmark.post_id == Post.id)
            .options(
                joinedload(Post.category),
                joinedload(Post.location),
                joinedload(Post.author),
                selectinload(Post.images),
            )
            .where(PostBookmark.user_id == current_user.id)
            .order_by(PostBookmark.created_at.desc())
            .offset(offset)
            .limit(limit)
        )

        posts = db.scalars(query).unique().all()

        return PaginatedPostsResponse(
            items=[PostListItemResponse.model_validate(p) for p in posts],
            page=page,
            limit=limit,
            total=total,
        )

    @staticmethod
    def get_my_posts(
        db: Session,
        current_user: User,
        page: int = 1,
        limit: int = 20,
    ) -> PaginatedPostsResponse:
        offset = (page - 1) * limit

        total = db.scalar(select(func.count(Post.id)).where(Post.user_id == current_user.id)) or 0

        query = (
            select(Post)
            .options(
                joinedload(Post.category),
                joinedload(Post.location),
                joinedload(Post.author),
                selectinload(Post.images),
            )
            .where(Post.user_id == current_user.id)
            .order_by(func.coalesce(Post.bumped_at, Post.created_at).desc())
            .offset(offset)
            .limit(limit)
        )

        posts = db.scalars(query).unique().all()

        return PaginatedPostsResponse(
            items=[PostListItemResponse.model_validate(post) for post in posts],
            page=page,
            limit=limit,
            total=total,
        )

    @staticmethod
    def update_post(
        db: Session,
        post_id: int,
        req: UpdatePostRequest,
        current_user: User,
    ) -> PostDetailResponse:
        post = db.get(Post, post_id)
        if not post:
            raise NotFoundException(code="POST_NOT_FOUND", message="Bài viết không tồn tại")

        # Must be owner or admin
        if post.user_id != current_user.id and current_user.role != UserRole.ADMIN:
            raise ForbiddenException(code="FORBIDDEN", message="Bạn không có quyền chỉnh sửa bài viết này")

        # Must be in editable state: pending, rejected, or approved
        if post.status not in (PostStatus.PENDING, PostStatus.REJECTED, PostStatus.APPROVED):
            raise ConflictException(
                code="INVALID_STATE_TRANSITION",
                message=f"Không thể chỉnh sửa bài viết đang ở trạng thái {post.status.value}",
            )

        if req.category_id is not None:
            if not db.get(Category, req.category_id):
                raise NotFoundException(code="CATEGORY_NOT_FOUND", message="Danh mục không tồn tại")
            post.category_id = req.category_id

        if req.location_id is not None:
            if not db.get(Location, req.location_id):
                raise NotFoundException(code="LOCATION_NOT_FOUND", message="Địa điểm không tồn tại")
            post.location_id = req.location_id

        if req.title is not None:
            post.title = req.title.strip()
        if req.description is not None:
            post.description = req.description.strip()
        if req.event_time is not None:
            post.event_time = req.event_time
        if req.storage_note is not None:
            post.storage_note = req.storage_note
        if req.contact_phone is not None:
            post.contact_phone = req.contact_phone
        if req.secret_details is not None:
            post.secret_details = req.secret_details

        if req.images is not None:
            # Delete old images
            db.query(PostImage).filter(PostImage.post_id == post.id).delete()
            # Add updated images
            for img in req.images:
                post_image = PostImage(
                    post_id=post.id,
                    url=img.url,
                    public_id=img.public_id,
                    sort_order=img.sort_order,
                )
                db.add(post_image)

        # SPEC §6.4: Nếu sửa tin đang approved hoặc rejected -> chuyển về pending để duyệt lại
        if post.status in (PostStatus.APPROVED, PostStatus.REJECTED):
            post.status = PostStatus.PENDING
            post.reject_reason = None

        db.commit()

        query = (
            select(Post)
            .options(
                joinedload(Post.category),
                joinedload(Post.location),
                joinedload(Post.author),
                selectinload(Post.images),
            )
            .where(Post.id == post.id)
        )
        updated_post = db.scalars(query).unique().one()

        return PostDetailResponse.model_validate(updated_post).model_copy(
            update={
                "is_owner": True,
                "secret_details": updated_post.secret_details,
            }
        )

    @staticmethod
    def delete_post(db: Session, post_id: int, current_user: User) -> dict[str, str]:
        post = db.scalar(select(Post).where(Post.id == post_id))
        if not post:
            raise NotFoundException(code="POST_NOT_FOUND", message="Không tìm thấy bài viết")

        if post.user_id != current_user.id and current_user.role != UserRole.ADMIN:
            raise ForbiddenException(code="FORBIDDEN", message="Bạn không có quyền xóa bài viết này")

        if post.status in (PostStatus.RESOLVED, PostStatus.HANDOVER_PENDING):
            raise ConflictException(
                code="CANNOT_DELETE_RESOLVED_POST",
                message="Không thể xóa bài viết đang chờ hoặc đã hoàn tất trao trả",
            )

        db.delete(post)
        db.commit()
        return {"message": "Đã xóa bài viết thành công"}

    @staticmethod
    def close_post(db: Session, post_id: int, current_user: User) -> PostDetailResponse:
        post = db.scalar(select(Post).where(Post.id == post_id))
        if not post:
            raise NotFoundException(code="POST_NOT_FOUND", message="Không tìm thấy bài viết")

        if post.user_id != current_user.id and current_user.role != UserRole.ADMIN:
            raise ForbiddenException(code="FORBIDDEN", message="Bạn không có quyền đóng bài viết này")

        if post.status in (PostStatus.RESOLVED, PostStatus.HANDOVER_PENDING):
            raise ConflictException(
                code="CANNOT_CLOSE_RESOLVED_POST",
                message="Không thể đóng bài viết đang chờ hoặc đã hoàn tất trao trả",
            )
        if post.status != PostStatus.APPROVED:
            raise ConflictException(
                code="INVALID_STATE_TRANSITION",
                message="Chỉ có thể đóng bài viết đang ở trạng thái công khai",
            )

        post.status = PostStatus.CLOSED

        # Chuyển mọi claim pending của bài này sang cancelled
        pending_claims = db.scalars(
            select(ClaimRequest).where(
                ClaimRequest.post_id == post.id,
                ClaimRequest.status == ClaimStatus.PENDING,
            )
        ).all()
        for c in pending_claims:
            c.status = ClaimStatus.CANCELLED
            c.admin_note = "Bài viết đã được chủ tin đóng lại"

        db.commit()

        query = (
            select(Post)
            .options(
                joinedload(Post.category),
                joinedload(Post.location),
                joinedload(Post.author),
                joinedload(Post.images),
            )
            .where(Post.id == post.id)
        )
        updated_post = db.scalars(query).unique().one()
        return PostDetailResponse.model_validate(updated_post).model_copy(
            update={
                "is_owner": True,
                "secret_details": updated_post.secret_details,
            }
        )

    @staticmethod
    def reopen_post(db: Session, post_id: int, current_user: User) -> PostDetailResponse:
        post = db.scalar(select(Post).where(Post.id == post_id))
        if not post:
            raise NotFoundException(code="POST_NOT_FOUND", message="Không tìm thấy bài viết")

        if post.user_id != current_user.id and current_user.role != UserRole.ADMIN:
            raise ForbiddenException(code="FORBIDDEN", message="Bạn không có quyền mở lại bài viết này")

        if post.status not in (PostStatus.ARCHIVED, PostStatus.CLOSED):
            raise ConflictException(
                code="INVALID_STATE_TRANSITION",
                message="Chỉ có thể mở lại bài viết đang ở trạng thái đã lưu trữ hoặc đã đóng",
            )

        now = datetime.now(UTC)
        post.status = PostStatus.APPROVED
        post.archived_at = None
        post.bumped_at = now
        db.commit()

        query = (
            select(Post)
            .options(
                joinedload(Post.category),
                joinedload(Post.location),
                joinedload(Post.author),
                joinedload(Post.images),
            )
            .where(Post.id == post.id)
        )
        updated_post = db.scalars(query).unique().one()
        return PostDetailResponse.model_validate(updated_post).model_copy(
            update={
                "is_owner": post.user_id == current_user.id,
                "secret_details": updated_post.secret_details,
            }
        )

    @staticmethod
    def report_post(db: Session, post_id: int, req: ReportPostRequest, current_user: User) -> dict[str, str]:
        post = db.scalar(select(Post).where(Post.id == post_id))
        if not post:
            raise NotFoundException(code="POST_NOT_FOUND", message="Không tìm thấy bài viết")

        if post.user_id == current_user.id:
            raise BadRequestException(
                code="CANNOT_REPORT_OWN_POST", message="Bạn không thể tự báo cáo bài viết của chính mình"
            )
        if post.status not in (PostStatus.APPROVED, PostStatus.HANDOVER_PENDING):
            raise BadRequestException(
                code="POST_NOT_REPORTABLE", message="Chỉ có thể báo cáo bài viết đang ở trạng thái công khai"
            )

        existing = db.scalar(
            select(PostReport.id).where(
                PostReport.post_id == post_id,
                PostReport.user_id == current_user.id,
            )
        )
        if existing:
            raise ConflictException(code="REPORT_ALREADY_EXISTS", message="Bạn đã gửi báo cáo cho bài viết này rồi")

        report = PostReport(
            post_id=post_id,
            user_id=current_user.id,
            reason=req.reason,
            detail=req.detail.strip() if req.detail else None,
            status=ReportStatus.OPEN,
        )
        db.add(report)

        post.report_count = (post.report_count or 0) + 1
        auto_hidden = False
        # SPEC §5: bài viết bị >= 3 report tự động ẩn về pending
        if post.report_count >= 3 and post.status == PostStatus.APPROVED:
            post.status = PostStatus.PENDING
            post.reject_reason = "Bài viết bị tạm ẩn do nhận nhiều báo cáo vi phạm từ người dùng"
            auto_hidden = True

        admin_ids = db.scalars(
            select(User.id).where(User.role == UserRole.ADMIN, User.is_active.is_(True))
        ).all()
        if isinstance(admin_ids, (list, tuple)):
            for admin_id in admin_ids:
                NotificationService.create(
                    db,
                    user_id=admin_id,
                    type="post_reported",
                    title="Bài viết tự động ẩn do nhiều báo cáo" if auto_hidden else "Có báo cáo vi phạm mới",
                    body=(
                        f"Bài '{post.title}' vừa nhận báo cáo ({req.reason.value}) từ {current_user.full_name}."
                        + (" Bài viết đã tự động tạm ẩn." if auto_hidden else "")
                    ),
                    data={"post_id": post.id},
                )

        db.commit()
        return {"message": "Đã gửi báo cáo vi phạm thành công. Cảm ơn đóng góp của bạn!"}

    @staticmethod
    def report_comment(
        db: Session,
        post_id: int,
        comment_id: int,
        req: ReportPostRequest,
        current_user: User,
    ) -> dict[str, str]:
        comment = db.scalar(
            select(PostComment).where(PostComment.id == comment_id, PostComment.post_id == post_id)
        )
        if not comment:
            raise NotFoundException(code="COMMENT_NOT_FOUND", message="Không tìm thấy bình luận")

        if comment.user_id == current_user.id:
            raise BadRequestException(
                code="CANNOT_REPORT_OWN_COMMENT",
                message="Bạn không thể tự báo cáo bình luận của chính mình",
            )

        existing = db.scalar(
            select(CommentReport.id).where(
                CommentReport.comment_id == comment_id,
                CommentReport.user_id == current_user.id,
            )
        )
        if existing:
            raise ConflictException(
                code="COMMENT_REPORT_ALREADY_EXISTS",
                message="Bạn đã gửi báo cáo cho bình luận này rồi",
            )

        report = CommentReport(
            comment_id=comment_id,
            user_id=current_user.id,
            reason=req.reason,
            detail=req.detail.strip() if req.detail else None,
            status=ReportStatus.OPEN,
        )
        db.add(report)

        admin_ids = db.scalars(
            select(User.id).where(User.role == UserRole.ADMIN, User.is_active.is_(True))
        ).all()
        if isinstance(admin_ids, (list, tuple)):
            for admin_id in admin_ids:
                NotificationService.create(
                    db,
                    user_id=admin_id,
                    type="comment_reported",
                    title="Có báo cáo bình luận vi phạm",
                    body=f"{current_user.full_name} báo cáo bình luận '{comment.content[:60]}' ({req.reason.value}).",
                    data={"post_id": post_id, "comment_id": comment_id},
                )

        db.commit()
        return {"message": "Đã gửi báo cáo bình luận vi phạm. Cảm ơn đóng góp của bạn!"}

    @staticmethod
    def get_comments(
        db: Session,
        post_id: int,
        page: int = 1,
        limit: int = 50,
        current_user: User | None = None,
    ) -> list[CommentResponse]:
        query = (
            select(PostComment)
            .options(joinedload(PostComment.user))
            .where(PostComment.post_id == post_id)
            .order_by(PostComment.created_at.asc())
            .offset((page - 1) * limit)
            .limit(limit)
        )
        comments = db.scalars(query).all()
        reported_ids: set[int] = set()
        if current_user is not None and comments:
            reported_ids = set(
                db.scalars(
                    select(CommentReport.comment_id).where(
                        CommentReport.user_id == current_user.id,
                        CommentReport.comment_id.in_([comment.id for comment in comments]),
                    )
                ).all()
            )

        return [
            CommentResponse.model_validate(comment).model_copy(
                update={"has_reported": comment.id in reported_ids}
            )
            for comment in comments
        ]

    @staticmethod
    def create_comment(db: Session, post_id: int, req: CreateCommentRequest, current_user: User) -> CommentResponse:
        post = db.scalar(select(Post).where(Post.id == post_id))
        if not post:
            raise NotFoundException(code="POST_NOT_FOUND", message="Không tìm thấy bài viết")

        if post.status not in (PostStatus.APPROVED, PostStatus.RESOLVED, PostStatus.HANDOVER_PENDING):
            raise BadRequestException(
                code="POST_NOT_COMMENTABLE", message="Chỉ có thể bình luận trên bài viết công khai"
            )

        comment = PostComment(
            post_id=post_id,
            user_id=current_user.id,
            content=req.content.strip(),
        )
        db.add(comment)
        db.flush()  

        # Notify post owner if commenter is not post owner
        if current_user.id != post.user_id:
            NotificationService.create(
                db,
                user_id=post.user_id,
                type="comment_added",
                title="Bình luận mới trên bài viết",
                body=f"{current_user.full_name} đã bình luận: '{comment.content[:50]}...'",
                data={"post_id": post.id, "comment_id": comment.id},
            )
        db.commit()  # Commit after creating notification to ensure comment ID is valid
        db.refresh(comment)  # Refresh to get the latest state of the comment after commit

        return CommentResponse.model_validate(comment)

    @staticmethod
    def delete_comment(db: Session, post_id: int, comment_id: int, current_user: User) -> dict[str, str]:
        comment = db.scalar(select(PostComment).where(PostComment.id == comment_id, PostComment.post_id == post_id))
        if not comment:
            raise NotFoundException(code="COMMENT_NOT_FOUND", message="Không tìm thấy bình luận")

        if comment.user_id != current_user.id and current_user.role != UserRole.ADMIN:
            raise ForbiddenException(code="FORBIDDEN", message="Bạn không có quyền xóa bình luận này")

        db.delete(comment)
        db.commit()
        return {"message": "Đã xóa bình luận thành công"}
