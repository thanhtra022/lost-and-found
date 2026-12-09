from typing import Annotated

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session
from datetime import UTC, datetime
from sqlalchemy import update
from app.models.refresh_token import RefreshToken
from app.core.errors import BadRequestException
from app.core.security import get_password_hash, verify_password
from app.deps import get_current_user, get_db
from app.models.user import User
from app.schemas.auth import MessageResponse, UserResponse
from app.schemas.user import ChangePasswordRequest, UpdateProfileRequest

router = APIRouter(prefix="/users", tags=["Users"])


@router.get("/me", response_model=UserResponse)
def get_my_profile(
    current_user: Annotated[User, Depends(get_current_user)],
) -> UserResponse:
    return UserResponse.model_validate(current_user)


@router.patch("/me", response_model=UserResponse)
def update_my_profile(
    req: UpdateProfileRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> UserResponse:
    if req.full_name is not None:
        current_user.full_name = req.full_name
    if req.phone is not None:
        current_user.phone = req.phone
    if req.avatar_url is not None:
        current_user.avatar_url = req.avatar_url
    if req.department is not None:
        current_user.department = req.department

    db.commit()
    db.refresh(current_user)
    return UserResponse.model_validate(current_user)


@router.patch("/me/password", response_model=MessageResponse)
def change_password(
    req: ChangePasswordRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> MessageResponse:
    if not verify_password(req.old_password, current_user.password_hash):
        raise BadRequestException(code="INVALID_OLD_PASSWORD", message="Mật khẩu cũ không chính xác")

    current_user.password_hash = get_password_hash(req.new_password)
    db.execute(
        update(RefreshToken)
        .where(RefreshToken.user_id == current_user.id, RefreshToken.revoked_at.is_(None))
        .values(revoked_at=datetime.now(UTC))
    )
        
    db.commit()

    return MessageResponse(message="Đổi mật khẩu thành công")
