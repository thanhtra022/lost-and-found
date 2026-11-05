from typing import Annotated, Literal

from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.orm import Session, joinedload

from app.core.errors import BadRequestException, ConflictException, NotFoundException
from app.deps import get_db, require_admin
from app.models.post import Post, PostStatus
from app.models.user import User
from app.schemas.post import (
    PaginatedPostsResponse,
    PostDetailResponse,
    PostListItemResponse,
)

router = APIRouter(prefix="/admin/posts", tags=["Admin"])


@router.get("/pending", response_model=PaginatedPostsResponse)
def get_pending_posts(
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
    page: int = Query(1, ge=1),
    limit: int = Query(20, ge=1, le=50),
) -> PaginatedPostsResponse:
    total = db.scalar(
        select(func.count(Post.id)).where(Post.status == PostStatus.PENDING)
    ) or 0

    query = (
        select(Post)
        .options(
            joinedload(Post.category),
            joinedload(Post.location),
            joinedload(Post.author),
            joinedload(Post.images),
        )
        .where(Post.status == PostStatus.PENDING)
        .order_by(Post.created_at.asc())
        .offset((page - 1) * limit)
        .limit(limit)
    )

    posts = db.scalars(query).unique().all()

    return PaginatedPostsResponse(
        items=[PostListItemResponse.model_validate(post) for post in posts],
        page=page,
        limit=limit,
        total=total,
    )


class ReviewPostRequest(BaseModel):
    decision: Literal["approve", "reject"]
    reason: str | None = Field(default=None, max_length=500)


@router.patch("/{post_id}/review", response_model=PostDetailResponse)
def review_post(
    post_id: int,
    req: ReviewPostRequest,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> PostDetailResponse:
    post = db.scalar(
        select(Post)
        .options(
            joinedload(Post.category),
            joinedload(Post.location),
            joinedload(Post.author),
            joinedload(Post.images),
        )
        .where(Post.id == post_id)
    )

    if post is None:
        raise NotFoundException(
            code="POST_NOT_FOUND",
            message="Không tìm thấy bài viết",
        )

    if post.status != PostStatus.PENDING:
        raise ConflictException(
            code="POST_ALREADY_REVIEWED",
            message="Bài viết này không còn ở trạng thái chờ duyệt",
        )

    if req.decision == "reject":
        reason = (req.reason or "").strip()
        if not reason:
            raise BadRequestException(
                code="REJECT_REASON_REQUIRED",
                message="Vui lòng nhập lý do từ chối",
            )
        post.status = PostStatus.REJECTED
        post.reject_reason = reason
    else:
        post.status = PostStatus.APPROVED
        post.reject_reason = None

    db.commit()
    db.refresh(post)
    return PostDetailResponse.model_validate(post)