from typing import Annotated, Literal
from datetime import datetime, UTC
from fastapi import APIRouter, Depends, Query
from pydantic import BaseModel, Field
from sqlalchemy import case, func, or_, select, update
from sqlalchemy.orm import Session, joinedload, selectinload

from app.core.errors import BadRequestException, ConflictException, NotFoundException
from app.deps import get_db, require_admin
from app.models.category import Category
from app.models.claim_request import ClaimRequest
from app.models.location import Location
from app.models.post import Post, PostStatus, PostType
from app.models.post_report import ReportStatus
from app.models.refresh_token import RefreshToken
from app.models.user import User
from app.schemas.auth import UserResponse
from app.schemas.master import (
    CategoryResponse,
    CreateCategoryRequest,
    CreateLocationRequest,
    LocationResponse,
    UpdateCategoryRequest,
    UpdateLocationRequest,
)
from app.schemas.post import (
    HandleCommentReportRequest,
    HandleReportRequest,
    PaginatedAdminCommentReportsResponse,
    PaginatedAdminReportsResponse,
    PaginatedPostsResponse,
    PostDetailResponse,
    PostListItemResponse,
)
from app.services.admin_report_service import AdminReportService
from app.services.notification_service import NotificationService
from app.services.post_lifecycle_service import PostLifecycleService

router = APIRouter(prefix="/admin", tags=["Admin"])


@router.get("/posts/pending", response_model=PaginatedPostsResponse)
def get_pending_posts(
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
    page: int = Query(1, ge=1),
    limit: int = Query(20, ge=1, le=50),
) -> PaginatedPostsResponse:
    total = db.scalar(select(func.count(Post.id)).where(Post.status == PostStatus.PENDING)) or 0

    query = (
        select(Post)
        .options(
            joinedload(Post.category),
            joinedload(Post.location),
            joinedload(Post.author),
            selectinload(Post.images),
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


@router.get("/posts", response_model=PaginatedPostsResponse)
def get_all_posts(
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
    status: PostStatus | None = Query(None),
    type: PostType | None = Query(None),
    q: str | None = Query(None),
    page: int = Query(1, ge=1),
    limit: int = Query(20, ge=1, le=50),
) -> PaginatedPostsResponse:
    base_query = select(Post)
    count_query = select(func.count(Post.id))

    if status:
        base_query = base_query.where(Post.status == status)
        count_query = count_query.where(Post.status == status)
    if type:
        base_query = base_query.where(Post.type == type)
        count_query = count_query.where(Post.type == type)
    if q and q.strip():
        term = f"%{q.strip()}%"
        cond = or_(Post.title.ilike(term), Post.description.ilike(term))
        base_query = base_query.where(cond)
        count_query = count_query.where(cond)

    total = db.scalar(count_query) or 0

    query = (
        base_query.options(
            joinedload(Post.category),
            joinedload(Post.location),
            joinedload(Post.author),
            selectinload(Post.images),
        )
        .order_by(Post.created_at.desc())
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


@router.patch("/posts/{post_id}/review", response_model=PostDetailResponse)
@router.patch("/posts/{post_id}/status", response_model=PostDetailResponse)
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

        # Gửi thông báo từ chối
        NotificationService.create(
            db,
            user_id=post.user_id,
            type="post_rejected",
            title="Bài đăng bị từ chối",
            body=f"Bài đăng '{post.title}' bị từ chối: {reason}",
            data={"post_id": post.id},
        )
    else:
        post.status = PostStatus.APPROVED
        post.reject_reason = None

        # Gửi thông báo phê duyệt
        NotificationService.create(
            db,
            user_id=post.user_id,
            type="post_approved",
            title="Bài đăng đã được duyệt",
            body=f"Bài đăng '{post.title}' của bạn đã được quản trị viên phê duyệt.",
            data={"post_id": post.id},
        )

    db.commit()
    db.refresh(post)
    return PostDetailResponse.model_validate(post)


@router.delete("/posts/{post_id}")
def delete_post_as_admin(
    post_id: int,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> dict[str, str]:
    post = db.scalar(select(Post).where(Post.id == post_id))
    if not post:
        raise NotFoundException(code="POST_NOT_FOUND", message="Không tìm thấy bài viết")

    db.delete(post)
    db.commit()
    return {"message": "Đã xóa bài viết thành công"}

@router.delete("/comment-reports/{report_id}")
def delete_handled_comment_report(
    report_id: int,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> dict[str, str]:
    return AdminReportService.delete_handled_comment_report(
        db=db,
        report_id=report_id,
    )

@router.delete("/reports/{report_id}")
def delete_handled_post_report(
    report_id: int,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> dict[str, str]:
    return AdminReportService.delete_handled_post_report(
        db=db,
        report_id=report_id,
    )


@router.patch("/posts/{post_id}/restore")
def restore_post_as_admin(
    post_id: int,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> dict[str, str]:
    return AdminReportService.restore_post(db=db, post_id=post_id)

@router.get("/reports", response_model=PaginatedAdminReportsResponse)
def get_post_reports(
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
    status: ReportStatus | None = Query(None),
    page: int = Query(1, ge=1),
    limit: int = Query(20, ge=1, le=50),
) -> PaginatedAdminReportsResponse:
    return AdminReportService.list_reports(db=db, status=status, page=page, limit=limit)


@router.patch("/reports/{report_id}/handle")
def handle_post_report(
    report_id: int,
    req: HandleReportRequest,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> dict[str, str]:
    return AdminReportService.handle_report(db=db, report_id=report_id, req=req)


@router.get("/comment-reports", response_model=PaginatedAdminCommentReportsResponse)
def get_comment_reports(
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
    status: ReportStatus | None = Query(None),
    page: int = Query(1, ge=1),
    limit: int = Query(20, ge=1, le=50),
) -> PaginatedAdminCommentReportsResponse:
    return AdminReportService.list_comment_reports(db=db, status=status, page=page, limit=limit)


@router.patch("/comment-reports/{report_id}/handle")
def handle_comment_report(
    report_id: int,
    req: HandleCommentReportRequest,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> dict[str, str]:
    return AdminReportService.handle_comment_report(db=db, report_id=report_id, req=req)


@router.get("/posts/lifecycle")
def get_post_lifecycle_stats(
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
    lost_days: int = Query(30, ge=1, le=365),
    found_days: int = Query(90, ge=1, le=365),
    purge_days: int = Query(180, ge=1, le=730),
) -> dict[str, int]:
    return PostLifecycleService.get_stats(
        db=db, lost_days=lost_days, found_days=found_days, purge_days=purge_days
    )


@router.post("/posts/archive-stale")
def archive_stale_posts(
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
    lost_days: int = Query(30, ge=1, le=365),
    found_days: int = Query(90, ge=1, le=365),
) -> dict[str, int | str]:
    return PostLifecycleService.archive_stale_posts(db=db, lost_days=lost_days, found_days=found_days)


@router.post("/posts/purge-expired")
def purge_expired_posts(
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
    purge_days: int = Query(180, ge=1, le=730),
) -> dict[str, int | str]:
    return PostLifecycleService.purge_expired_posts(db=db, purge_days=purge_days)


@router.get("/users", response_model=list[UserResponse])
def get_users_list(
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
    q: str | None = Query(None),
    page: int = Query(1, ge=1),
    limit: int = Query(20, ge=1, le=50),
) -> list[UserResponse]:
    query = select(User)
    if q and q.strip():
        term = f"%{q.strip()}%"
        query = query.where(
            or_(
                User.full_name.ilike(term),
                User.email.ilike(term),
                User.user_code.ilike(term),
            )
        )

    users = db.scalars(query.order_by(User.created_at.desc()).offset((page - 1) * limit).limit(limit)).all()
    return [UserResponse.model_validate(u) for u in users]


@router.patch("/users/{user_id}/toggle-active", response_model=UserResponse)
@router.patch("/users/{user_id}/status", response_model=UserResponse)
def toggle_user_active(
    user_id: int,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> UserResponse:
    user = db.scalar(select(User).where(User.id == user_id))
    if not user:
        raise NotFoundException(code="USER_NOT_FOUND", message="Không tìm thấy người dùng")

    if user.id == _admin.id:
        raise BadRequestException(code="CANNOT_BLOCK_SELF", message="Không thể tự khóa tài khoản của chính mình")

    user.is_active = not user.is_active
    if not user.is_active:
        db.execute(
            update(RefreshToken)
            .where(RefreshToken.user_id == user.id, RefreshToken.revoked_at.is_(None))
            .values(revoked_at=datetime.now(UTC))
        )
    db.commit()
    db.refresh(user)
    return UserResponse.model_validate(user)


class TopLocationStat(BaseModel):
    location_id: int | None
    location_name: str
    count: int


class StatusStat(BaseModel):
    status: str
    count: int


class CategoryStat(BaseModel):
    category_id: int
    category_name: str
    total_count: int
    lost_count: int
    found_count: int


class LocationStat(BaseModel):
    location_id: int
    location_name: str
    total_count: int
    lost_count: int
    found_count: int


class AdminStatisticsResponse(BaseModel):
    total_posts: int
    total_lost: int
    total_found: int
    total_resolved: int
    total_pending: int
    active_posts: int = 0
    total_handover_pending: int = 0
    total_users: int
    total_claims: int
    resolved_rate: float
    top_locations: list[TopLocationStat]
    by_status: list[StatusStat]
    by_category: list[CategoryStat]
    by_location: list[LocationStat]


@router.get("/statistics", response_model=AdminStatisticsResponse)
def get_admin_statistics(
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> AdminStatisticsResponse:
    total_posts = db.scalar(select(func.count(Post.id))) or 0
    total_lost = db.scalar(select(func.count(Post.id)).where(Post.type == PostType.LOST)) or 0
    total_found = db.scalar(select(func.count(Post.id)).where(Post.type == PostType.FOUND)) or 0
    total_resolved = db.scalar(select(func.count(Post.id)).where(Post.status == PostStatus.RESOLVED)) or 0
    total_pending = db.scalar(select(func.count(Post.id)).where(Post.status == PostStatus.PENDING)) or 0
    total_users = db.scalar(select(func.count(User.id))) or 0
    total_claims = db.scalar(select(func.count(ClaimRequest.id))) or 0

    resolved_rate = round((total_resolved / total_posts * 100), 1) if total_posts > 0 else 0.0

    top_loc_rows = db.execute(
        select(
            Post.location_id,
            Location.name,
            func.count(Post.id).label("post_count"),
        )
        .join(Location, Post.location_id == Location.id, isouter=True)
        .group_by(Post.location_id, Location.name)
        .order_by(func.count(Post.id).desc())
        .limit(5)
    ).all()

    top_locations = [
        TopLocationStat(
            location_id=row[0],
            location_name=row[1] or "Chưa xác định",
            count=row[2],
        )
        for row in top_loc_rows
    ]

    # Thống kê theo trạng thái
    status_rows = db.execute(select(Post.status, func.count(Post.id)).group_by(Post.status)).all()
    by_status = [
        StatusStat(status=row[0].value if hasattr(row[0], "value") else str(row[0]), count=row[1])
        for row in status_rows
    ]
    status_counts = {s.status: s.count for s in by_status}
    active_posts = status_counts.get("approved", 0)
    total_handover_pending = status_counts.get("handover_pending", 0)

    # Thống kê theo danh mục (tổng, mất, nhặt)
    cat_rows = db.execute(
        select(
            Category.id,
            Category.name,
            func.count(Post.id).label("total_count"),
            func.coalesce(func.sum(case((Post.type == PostType.LOST, 1), else_=0)), 0).label("lost_count"),
            func.coalesce(func.sum(case((Post.type == PostType.FOUND, 1), else_=0)), 0).label("found_count"),
        )
        .join(Post, Post.category_id == Category.id, isouter=True)
        .group_by(Category.id, Category.name)
        .order_by(func.count(Post.id).desc())
    ).all()
    by_category = [
        CategoryStat(
            category_id=row[0],
            category_name=row[1],
            total_count=row[2] or 0,
            lost_count=int(row[3] or 0),
            found_count=int(row[4] or 0),
        )
        for row in cat_rows
    ]

    # Thống kê theo địa điểm (tổng, mất, nhặt)
    loc_rows = db.execute(
        select(
            Location.id,
            Location.name,
            func.count(Post.id).label("total_count"),
            func.coalesce(func.sum(case((Post.type == PostType.LOST, 1), else_=0)), 0).label("lost_count"),
            func.coalesce(func.sum(case((Post.type == PostType.FOUND, 1), else_=0)), 0).label("found_count"),
        )
        .join(Post, Post.location_id == Location.id, isouter=True)
        .group_by(Location.id, Location.name)
        .order_by(func.count(Post.id).desc())
    ).all()
    by_location = [
        LocationStat(
            location_id=row[0],
            location_name=row[1],
            total_count=row[2] or 0,
            lost_count=int(row[3] or 0),
            found_count=int(row[4] or 0),
        )
        for row in loc_rows
    ]

    return AdminStatisticsResponse(
        total_posts=total_posts,
        total_lost=total_lost,
        total_found=total_found,
        total_resolved=total_resolved,
        total_pending=total_pending,
        active_posts=active_posts,
        total_handover_pending=total_handover_pending,
        total_users=total_users,
        total_claims=total_claims,
        resolved_rate=resolved_rate,
        top_locations=top_locations,
        by_status=by_status,
        by_category=by_category,
        by_location=by_location,
    )


# ------------------ CATEGORIES & LOCATIONS CRUD ------------------


@router.post("/categories", response_model=CategoryResponse, status_code=201)
def create_category(
    req: CreateCategoryRequest,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> CategoryResponse:
    existing = db.scalar(select(Category).where(Category.name == req.name.strip()))
    if existing:
        raise ConflictException(code="CATEGORY_EXISTS", message="Danh mục này đã tồn tại")

    category = Category(name=req.name.strip(), icon=req.icon.strip() if req.icon else "folder")
    db.add(category)
    db.commit()
    db.refresh(category)
    return CategoryResponse.model_validate(category)


@router.patch("/categories/{category_id}", response_model=CategoryResponse)
def update_category(
    category_id: int,
    req: UpdateCategoryRequest,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> CategoryResponse:
    category = db.scalar(select(Category).where(Category.id == category_id))
    if not category:
        raise NotFoundException(code="CATEGORY_NOT_FOUND", message="Không tìm thấy danh mục")

    if req.name is not None and req.name.strip():
        existing = db.scalar(select(Category).where(Category.name == req.name.strip(), Category.id != category_id))
        if existing:
            raise ConflictException(code="CATEGORY_EXISTS", message="Tên danh mục này đã tồn tại")
        category.name = req.name.strip()
    if req.icon is not None:
        category.icon = req.icon.strip()

    db.commit()
    db.refresh(category)
    return CategoryResponse.model_validate(category)


@router.delete("/categories/{category_id}")
def delete_category(
    category_id: int,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> dict[str, str]:
    category = db.scalar(select(Category).where(Category.id == category_id))
    if not category:
        raise NotFoundException(code="CATEGORY_NOT_FOUND", message="Không tìm thấy danh mục")

    post_count = db.scalar(select(func.count(Post.id)).where(Post.category_id == category_id)) or 0
    if post_count > 0:
        raise BadRequestException(
            code="CATEGORY_IN_USE",
            message=f"Không thể xóa danh mục '{category.name}' vì đang có {post_count} bài viết liên kết",
        )

    db.delete(category)
    db.commit()
    return {"message": "Đã xóa danh mục thành công"}


@router.post("/locations", response_model=LocationResponse, status_code=201)
def create_location(
    req: CreateLocationRequest,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> LocationResponse:
    existing = db.scalar(select(Location).where(Location.name == req.name.strip()))
    if existing:
        raise ConflictException(code="LOCATION_EXISTS", message="Địa điểm này đã tồn tại")

    location = Location(name=req.name.strip(), description=req.description.strip() if req.description else None)
    db.add(location)
    db.commit()
    db.refresh(location)
    return LocationResponse.model_validate(location)


@router.patch("/locations/{location_id}", response_model=LocationResponse)
def update_location(
    location_id: int,
    req: UpdateLocationRequest,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> LocationResponse:
    location = db.scalar(select(Location).where(Location.id == location_id))
    if not location:
        raise NotFoundException(code="LOCATION_NOT_FOUND", message="Không tìm thấy địa điểm")

    if req.name is not None and req.name.strip():
        existing = db.scalar(select(Location).where(Location.name == req.name.strip(), Location.id != location_id))
        if existing:
            raise ConflictException(code="LOCATION_EXISTS", message="Tên địa điểm này đã tồn tại")
        location.name = req.name.strip()
    if req.description is not None:
        location.description = req.description.strip() if req.description.strip() else None

    db.commit()
    db.refresh(location)
    return LocationResponse.model_validate(location)


@router.delete("/locations/{location_id}")
def delete_location(
    location_id: int,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> dict[str, str]:
    location = db.scalar(select(Location).where(Location.id == location_id))
    if not location:
        raise NotFoundException(code="LOCATION_NOT_FOUND", message="Không tìm thấy địa điểm")

    post_count = db.scalar(select(func.count(Post.id)).where(Post.location_id == location_id)) or 0
    if post_count > 0:
        raise BadRequestException(
            code="LOCATION_IN_USE",
            message=f"Không thể xóa địa điểm '{location.name}' vì đang có {post_count} bài viết liên kết",
        )

    db.delete(location)
    db.commit()
    return {"message": "Đã xóa địa điểm thành công"}
