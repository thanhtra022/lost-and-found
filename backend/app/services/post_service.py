from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session, joinedload

from app.core.errors import ConflictException, ForbiddenException, NotFoundException
from app.models.category import Category
from app.models.claim_request import ClaimRequest, ClaimStatus
from app.models.location import Location
from app.models.post import Post, PostStatus, PostType
from app.models.post_bookmark import PostBookmark
from app.models.post_image import PostImage
from app.models.user import User, UserRole
from app.schemas.post import (
    CreatePostRequest,
    PaginatedPostsResponse,
    PostDetailResponse,
    PostListItemResponse,
    UpdatePostRequest,
)


class PostService:
    @staticmethod
    def create_post(db: Session, req: CreatePostRequest, current_user: User) -> PostDetailResponse:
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
                joinedload(Post.images),
            )
            .where(Post.status == PostStatus.APPROVED)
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

        if post.status not in (PostStatus.APPROVED, PostStatus.RESOLVED):
            if not is_owner and not is_admin:
                raise ForbiddenException(
                    code="FORBIDDEN",
                    message="Bạn không có quyền xem bài viết này",
                )

        visible_secret_details = post.secret_details if (is_owner or is_admin) else None

        is_bookmarked = False
        has_claimed = False
        my_claim_status = None
        if current_user is not None:
            bookmark_exists = db.scalar(
                select(PostBookmark.id).where(
                    PostBookmark.user_id == current_user.id,
                    PostBookmark.post_id == post.id,
                )
            )
            is_bookmarked = bookmark_exists is not None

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
                joinedload(Post.images),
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
                joinedload(Post.images),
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
    def delete_post(db: Session, post_id: int, current_user: User) -> dict[str, str]:
        post = db.scalar(select(Post).where(Post.id == post_id))
        if not post:
            raise NotFoundException(code="POST_NOT_FOUND", message="Không tìm thấy bài viết")

        if post.user_id != current_user.id and current_user.role != UserRole.ADMIN:
            raise ForbiddenException(code="FORBIDDEN", message="Bạn không có quyền xóa bài viết này")

        if post.status == PostStatus.RESOLVED:
            raise ConflictException(
                code="CANNOT_DELETE_RESOLVED_POST",
                message="Không thể xóa bài viết đã hoàn tất trao trả",
            )

        db.delete(post)
        db.commit()
        return {"message": "Đã xóa bài viết thành công"}
