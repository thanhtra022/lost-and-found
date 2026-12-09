from typing import Annotated

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.orm import Session

from app.deps import (
    get_current_user,
    get_db,
    get_optional_current_user,
    require_valid_student,
)
from app.models.post import PostType
from app.models.user import User
from app.schemas.post import (
    BookmarkToggleResponse,
    CommentResponse,
    CreateCommentRequest,
    CreatePostRequest,
    PaginatedPostsResponse,
    PostDetailResponse,
    ReportPostRequest,
    UpdatePostRequest,
)
from app.services.post_service import PostService

router = APIRouter(prefix="/posts", tags=["Posts"])


@router.post(
    "",
    response_model=PostDetailResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_post(
    req: CreatePostRequest,
    current_user: Annotated[User, Depends(require_valid_student)],
    db: Annotated[Session, Depends(get_db)],
) -> PostDetailResponse:
    return PostService.create_post(
        db=db,
        req=req,
        current_user=current_user,
    )


@router.get("", response_model=PaginatedPostsResponse)
def get_posts(
    db: Annotated[Session, Depends(get_db)],
    type: PostType | None = Query(None, description="Loại tin: lost hoặc found"),
    category_id: int | None = Query(None, description="Lọc theo danh mục"),
    location_id: int | None = Query(None, description="Lọc theo địa điểm"),
    q: str | None = Query(None, description="Tìm kiếm từ khóa trong tiêu đề và nội dung"),
    page: int = Query(1, ge=1, description="Trang hiện tại"),
    limit: int = Query(20, ge=1, le=50, description="Số lượng tin trên mỗi trang"),
) -> PaginatedPostsResponse:
    return PostService.get_public_posts(
        db=db,
        post_type=type,
        category_id=category_id,
        location_id=location_id,
        q=q,
        page=page,
        limit=limit,
    )


@router.get("/my-posts", response_model=PaginatedPostsResponse)
def get_my_posts(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
    page: int = Query(1, ge=1, description="Trang hiện tại"),
    limit: int = Query(20, ge=1, le=50, description="Số lượng tin trên mỗi trang"),
) -> PaginatedPostsResponse:
    return PostService.get_my_posts(
        db=db,
        current_user=current_user,
        page=page,
        limit=limit,
    )


@router.get("/search", response_model=PaginatedPostsResponse)
def search_posts(
    db: Annotated[Session, Depends(get_db)],
    q: str = Query(..., min_length=1, description="Từ khóa tìm kiếm"),
    type: PostType | None = Query(None, description="Loại tin: lost hoặc found"),
    category_id: int | None = Query(None, description="Lọc theo danh mục"),
    location_id: int | None = Query(None, description="Lọc theo địa điểm"),
    page: int = Query(1, ge=1, description="Trang hiện tại"),
    limit: int = Query(20, ge=1, le=50, description="Số tin trên mỗi trang"),
) -> PaginatedPostsResponse:
    return PostService.get_public_posts(
        db=db,
        post_type=type,
        category_id=category_id,
        location_id=location_id,
        q=q,
        page=page,
        limit=limit,
    )


@router.get("/bookmarks/my-bookmarks", response_model=PaginatedPostsResponse)
def get_my_bookmarks(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
    page: int = Query(1, ge=1, description="Trang hiện tại"),
    limit: int = Query(20, ge=1, le=50, description="Số lượng tin trên mỗi trang"),
) -> PaginatedPostsResponse:
    return PostService.get_my_bookmarks(
        db=db,
        current_user=current_user,
        page=page,
        limit=limit,
    )


@router.get("/{id}", response_model=PostDetailResponse)
def get_post_detail(
    id: int,
    db: Annotated[Session, Depends(get_db)],
    current_user: Annotated[User | None, Depends(get_optional_current_user)],
) -> PostDetailResponse:
    return PostService.get_post_detail(db=db, post_id=id, current_user=current_user)


@router.patch("/{id}", response_model=PostDetailResponse)
def update_post(
    id: int,
    req: UpdatePostRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> PostDetailResponse:
    return PostService.update_post(
        db=db,
        post_id=id,
        req=req,
        current_user=current_user,
    )


@router.delete("/{id}")
def delete_post(
    id: int,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> dict[str, str]:
    return PostService.delete_post(db=db, post_id=id, current_user=current_user)


@router.patch("/{id}/close", response_model=PostDetailResponse)
def close_post(
    id: int,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> PostDetailResponse:
    return PostService.close_post(db=db, post_id=id, current_user=current_user)


@router.patch("/{id}/reopen", response_model=PostDetailResponse)
def reopen_post(
    id: int,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> PostDetailResponse:
    return PostService.reopen_post(db=db, post_id=id, current_user=current_user)


@router.post("/{id}/report")
def report_post(
    id: int,
    req: ReportPostRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> dict[str, str]:
    return PostService.report_post(db=db, post_id=id, req=req, current_user=current_user)


@router.get("/{id}/comments", response_model=list[CommentResponse])
def get_post_comments(
    id: int,
    db: Annotated[Session, Depends(get_db)],
    current_user: Annotated[User | None, Depends(get_optional_current_user)],
    page: int = Query(1, ge=1),
    limit: int = Query(50, ge=1, le=100),
) -> list[CommentResponse]:
    return PostService.get_comments(
        db=db,
        post_id=id,
        page=page,
        limit=limit,
        current_user=current_user,
    )


@router.post("/{id}/comments", response_model=CommentResponse, status_code=status.HTTP_201_CREATED)
def create_post_comment(
    id: int,
    req: CreateCommentRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> CommentResponse:
    return PostService.create_comment(db=db, post_id=id, req=req, current_user=current_user)


@router.delete("/{id}/comments/{comment_id}")
def delete_post_comment(
    id: int,
    comment_id: int,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> dict[str, str]:
    return PostService.delete_comment(db=db, post_id=id, comment_id=comment_id, current_user=current_user)


@router.post("/{id}/comments/{comment_id}/report")
def report_post_comment(
    id: int,
    comment_id: int,
    req: ReportPostRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> dict[str, str]:
    return PostService.report_comment(
        db=db, post_id=id, comment_id=comment_id, req=req, current_user=current_user
    )


@router.post("/{id}/bookmark", response_model=BookmarkToggleResponse)
def toggle_bookmark(
    id: int,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> BookmarkToggleResponse:
    bookmarked = PostService.toggle_bookmark(db=db, post_id=id, current_user=current_user)
    msg = "Đã lưu tin vào danh sách yêu thích" if bookmarked else "Đã bỏ lưu tin"
    return BookmarkToggleResponse(bookmarked=bookmarked, message=msg)
