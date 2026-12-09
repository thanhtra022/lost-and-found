from typing import Annotated

from fastapi import APIRouter, Depends, Request, status
from sqlalchemy.orm import Session

from app.deps import get_current_user, get_db
from app.models.user import User
from app.schemas.auth import (
    ForgotPasswordRequest,
    MessageResponse,
    RefreshTokenRequest,
    ResetPasswordRequest,
    ResetTokenResponse,
    TokenResponse,
    UserLoginRequest,
    UserRegisterRequest,
    UserResponse,
    VerifyResetCodeRequest,
)
from app.services.auth_service import AuthService

router = APIRouter(prefix="/auth", tags=["Auth"])


@router.post("/register", status_code=status.HTTP_201_CREATED, response_model=UserResponse)
def register(
    req: UserRegisterRequest,
    db: Annotated[Session, Depends(get_db)],
) -> UserResponse:
    return AuthService.register(db, req)


@router.post("/login", response_model=TokenResponse)
def login(
    req: UserLoginRequest,
    request: Request,
    db: Annotated[Session, Depends(get_db)],
) -> TokenResponse:
    user_agent = request.headers.get("user-agent")
    return AuthService.login(db, req, device_info=user_agent)


@router.post("/refresh", response_model=TokenResponse)
def refresh(
    req: RefreshTokenRequest,
    request: Request,
    db: Annotated[Session, Depends(get_db)],
) -> TokenResponse:
    user_agent = request.headers.get("user-agent")
    return AuthService.refresh(db, req, device_info=user_agent)


@router.post("/logout", response_model=MessageResponse)
def logout(
    req: RefreshTokenRequest,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> MessageResponse:
    AuthService.logout(db, req, current_user)
    return MessageResponse(message="Đăng xuất thành công")


@router.post("/logout-all", response_model=MessageResponse)
def logout_all(
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> MessageResponse:
    AuthService.logout_all(db, current_user)
    return MessageResponse(message="Đã đăng xuất khỏi tất cả thiết bị")


@router.post("/forgot-password", response_model=MessageResponse)
def forgot_password(
    req: ForgotPasswordRequest,
    db: Annotated[Session, Depends(get_db)],
) -> MessageResponse:
    AuthService.forgot_password(db, req.email)
    return MessageResponse(message="Nếu email tồn tại trong hệ thống, bạn sẽ nhận được mã OTP đặt lại mật khẩu")


@router.post("/verify-reset-code", response_model=ResetTokenResponse)
def verify_reset_code(
    req: VerifyResetCodeRequest,
    db: Annotated[Session, Depends(get_db)],
) -> ResetTokenResponse:
    return AuthService.verify_reset_code(db, req)


@router.post("/reset-password", response_model=MessageResponse)
def reset_password(
    req: ResetPasswordRequest,
    db: Annotated[Session, Depends(get_db)],
) -> MessageResponse:
    AuthService.reset_password(db, req)
    return MessageResponse(message="Đặt lại mật khẩu thành công. Vui lòng đăng nhập lại")
