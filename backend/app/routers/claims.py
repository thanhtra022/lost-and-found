from sqlalchemy import func, or_, select

from typing import Annotated

from fastapi import APIRouter, Depends, Query

from sqlalchemy.orm import Session, joinedload


from app.core.errors import ForbiddenException, NotFoundException
from app.deps import get_current_user, get_db, require_admin
from app.models.claim_request import ClaimRequest, ClaimStatus
from app.models.post import Post
from app.models.user import User
from app.schemas.claim import (
    AcceptClaimRequest,
    ClaimResponse,
    ConfirmHandoverRequest,
    CreateClaimRequest,
    RejectClaimRequest,
    ResolveClaimRequest,
    AdminClaimResponse,
    AdminClaimCountsResponse,
    AdminClaimPageResponse,
)
from app.services.claim_service import ClaimService

router = APIRouter(tags=["Claims"])


@router.post("/claims", response_model=ClaimResponse)
def create_claim(
    req: CreateClaimRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> ClaimResponse:
    claim = ClaimService.create_claim(
        db=db,
        post_id=req.post_id,
        claimant_id=current_user.id,
        description=req.description,
        evidence_images=req.evidence_images,
    )
    response = ClaimResponse.model_validate(claim)

    if claim.claimant_id != current_user.id:
        response = response.model_copy(update={"handover_code": None})

    return response


@router.get("/claims/my-claims", response_model=list[ClaimResponse])
def get_my_claims(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
    page: int = Query(1, ge=1),
    limit: int = Query(20, ge=1, le=50),
) -> list[ClaimResponse]:
    stmt = (
        select(ClaimRequest)
        .options(
            joinedload(ClaimRequest.post).joinedload(Post.images),
            joinedload(ClaimRequest.post).joinedload(Post.category),
            joinedload(ClaimRequest.post).joinedload(Post.location),
            joinedload(ClaimRequest.post).joinedload(Post.author),
        )
        .where(ClaimRequest.claimant_id == current_user.id)
        .order_by(ClaimRequest.created_at.desc())
        .offset((page - 1) * limit)
        .limit(limit)
    )
    claims = db.scalars(stmt).unique().all()
    return [ClaimResponse.model_validate(c) for c in claims]


@router.get("/claims/{claim_id}", response_model=ClaimResponse)
def get_claim_detail(
    claim_id: int,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> ClaimResponse:
    claim = db.scalar(
        select(ClaimRequest)
        .options(
            joinedload(ClaimRequest.claimant),
            joinedload(ClaimRequest.post).joinedload(Post.images),
        )
        .where(ClaimRequest.id == claim_id)
    )
    if not claim:
        raise NotFoundException(code="CLAIM_NOT_FOUND", message="Không tìm thấy yêu cầu nhận đồ")

    # Quyền xem: Chỉ người gửi đơn, người đăng bài nhận đồ hoặc admin mới được xem
    if (
        current_user.role.value != "admin"
        and claim.claimant_id != current_user.id
        and claim.post.user_id != current_user.id
    ):
        raise ForbiddenException(code="FORBIDDEN_CLAIM_ACCESS", message="Bạn không có quyền xem đơn này")

    response = ClaimResponse.model_validate(claim)

    if claim.claimant_id != current_user.id:
        response = response.model_copy(update={"handover_code": None})

    return response


# ------------------ ADMIN CLAIMS ------------------


@router.get(
    "/admin/claims/counts",
    response_model=AdminClaimCountsResponse,
)
def get_admin_claim_counts(
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> AdminClaimCountsResponse:
    pending = db.scalar(
        select(func.count(ClaimRequest.id)).where(
            ClaimRequest.status == ClaimStatus.PENDING
        )
    ) or 0

    accepted = db.scalar(
        select(func.count(ClaimRequest.id)).where(
            ClaimRequest.status == ClaimStatus.ACCEPTED
        )
    ) or 0

    return AdminClaimCountsResponse(pending=pending, accepted=accepted)


@router.get("/admin/claims", response_model=AdminClaimPageResponse)
def get_admin_claims(
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
    status: ClaimStatus | None = Query(None),
    page: int = Query(1, ge=1),
    limit: int = Query(20, ge=1, le=50),
    q: str | None = Query(None, max_length=100),
) -> AdminClaimPageResponse:
    filters = []

    if status:
        filters.append(ClaimRequest.status == status)

    if q and q.strip():
        term = q.strip()
        pattern = f"%{term}%"

        search_conditions = [
            ClaimRequest.post.has(Post.title.ilike(pattern)),
            ClaimRequest.claimant.has(
                or_(
                    User.full_name.ilike(pattern),
                    User.email.ilike(pattern),
                    User.user_code.ilike(pattern),
                    User.phone.ilike(pattern),
                )
            ),
        ]

        if term.isdecimal():
            search_conditions.append(ClaimRequest.id == int(term))

        filters.append(or_(*search_conditions))

    total = db.scalar(
        select(func.count(ClaimRequest.id)).where(*filters)
    ) or 0

    stmt = (
        select(ClaimRequest)
        .options(
            joinedload(ClaimRequest.claimant),
            joinedload(ClaimRequest.post).joinedload(Post.images),
            joinedload(ClaimRequest.post).joinedload(Post.category),
            joinedload(ClaimRequest.post).joinedload(Post.location),
            joinedload(ClaimRequest.post).joinedload(Post.author),
        )
        .where(*filters)
        .order_by(ClaimRequest.created_at.desc())
        .offset((page - 1) * limit)
        .limit(limit)
    )

    claims = db.scalars(stmt).unique().all()
    return AdminClaimPageResponse(
        items=[AdminClaimResponse.model_validate(c) for c in claims],
        total=total,
        page=page,
        limit=limit
    )


@router.patch(
    "/admin/claims/{claim_id}/accept",
    response_model=AdminClaimResponse,
)
def accept_claim(
    claim_id: int,
    req: AcceptClaimRequest,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> AdminClaimResponse:
    accepted_claim = ClaimService.accept_claim(
        db=db,
        claim_id=claim_id,
        admin_id=_admin.id,
        admin_note=req.admin_note,
    )
    return AdminClaimResponse.model_validate(accepted_claim)


@router.patch("/admin/claims/{claim_id}/confirm-handover", response_model=AdminClaimResponse)
def confirm_claim_handover(
    claim_id: int,
    req: ConfirmHandoverRequest,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> AdminClaimResponse:
    completed_claim = ClaimService.confirm_handover(
        db=db,
        claim_id=claim_id,
        admin_id=_admin.id,
        handover_code=req.handover_code,
        handover_proof_image=req.handover_proof_image,
        admin_note=req.admin_note,
    )
    return AdminClaimResponse.model_validate(completed_claim)


@router.patch("/admin/claims/{claim_id}/cancel-handover", response_model=AdminClaimResponse)
def cancel_claim_handover(
    claim_id: int,
    req: RejectClaimRequest,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> AdminClaimResponse:
    cancelled_claim = ClaimService.cancel_handover(
        db=db,
        claim_id=claim_id,
        admin_id=_admin.id,
        reason=req.admin_note,
    )
    return AdminClaimResponse.model_validate(cancelled_claim)


@router.patch("/admin/claims/{claim_id}/resolve", response_model=AdminClaimResponse)
def resolve_claim_handover(
    claim_id: int,
    req: ResolveClaimRequest,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> AdminClaimResponse:
    resolved_claim = ClaimService.resolve_handover(
        db=db,
        claim_id=claim_id,
        admin_id=_admin.id,
        handover_proof_image=req.handover_proof_image,
        admin_note=req.admin_note,
    )
    return AdminClaimResponse.model_validate(resolved_claim)


@router.patch("/admin/claims/{claim_id}/reject", response_model=AdminClaimResponse)
def reject_claim(
    claim_id: int,
    req: RejectClaimRequest,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> AdminClaimResponse:
    claim = ClaimService.reject_claim(
        db=db,
        claim_id=claim_id,
        admin_id=_admin.id,
        reason=req.admin_note,
    )
    return AdminClaimResponse.model_validate(claim)


@router.delete("/admin/claims/{claim_id}")
def delete_finished_claim(
    claim_id: int,
    _admin: Annotated[User, Depends(require_admin)],
    db: Annotated[Session, Depends(get_db)],
) -> dict[str, str]:
    return ClaimService.delete_finished_claim(
        db=db,
        claim_id=claim_id,
    )