from collections.abc import Generator
from typing import Annotated

from fastapi import Depends
from fastapi.security import OAuth2PasswordBearer
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.database import SessionLocal
from app.core.errors import ForbiddenException, UnauthorizedException
from app.core.security import decode_token
from app.models.user import User, UserRole

oauth2_scheme = OAuth2PasswordBearer(tokenUrl="/api/v1/auth/login")
oauth2_scheme_optional = OAuth2PasswordBearer(tokenUrl="/api/v1/auth/login", auto_error=False)


def get_db() -> Generator[Session, None, None]:
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


async def get_current_user(
    token: Annotated[str, Depends(oauth2_scheme)],
    db: Annotated[Session, Depends(get_db)],
) -> User:
    payload = decode_token(token)

    token_type = payload.get("type")
    user_id_str = payload.get("sub")

    if token_type != "access" or not user_id_str:
        raise UnauthorizedException(code="INVALID_TOKEN", message="Token không hợp lệ")

    try:
        user_id = int(user_id_str)
    except (ValueError, TypeError) as err:
        raise UnauthorizedException(code="INVALID_TOKEN", message="Token không hợp lệ") from err

    stmt = select(User).where(User.id == user_id)
    user = db.scalar(stmt)

    if not user:
        raise UnauthorizedException(code="INVALID_TOKEN", message="Người dùng không tồn tại")

    if not user.is_active:
        raise ForbiddenException(code="ACCOUNT_DISABLED", message="Tài khoản đã bị vô hiệu hóa")

    return user


async def require_valid_student(
    current_user: Annotated[User, Depends(get_current_user)],
) -> User:
    if current_user.role not in (UserRole.STUDENT, UserRole.LECTURER):
        raise ForbiddenException(
            code="STUDENT_ACCOUNT_REQUIRED",
            message="Chỉ tài khoản sinh viên hoặc giảng viên mới được đăng tin",
        )

    if not current_user.is_verified:
        raise ForbiddenException(
            code="STUDENT_ACCOUNT_NOT_VERIFIED",
            message="Tài khoản sinh viên chưa được xác thực",
        )

    return current_user


async def get_optional_current_user(
    token: Annotated[str | None, Depends(oauth2_scheme_optional)],
    db: Annotated[Session, Depends(get_db)],
) -> User | None:
    if not token:
        return None
    try:
        payload = decode_token(token)
        token_type = payload.get("type")
        user_id_str = payload.get("sub")
        if token_type != "access" or not user_id_str:
            return None
        user_id = int(user_id_str)
        stmt = select(User).where(User.id == user_id)
        user = db.scalar(stmt)
        if not user or not user.is_active:
            return None
        return user
    except Exception:
        return None


async def require_admin(
    current_user: Annotated[User, Depends(get_current_user)],
) -> User:
    if current_user.role != UserRole.ADMIN:
        raise ForbiddenException(code="FORBIDDEN", message="Chỉ quản trị viên mới có quyền thực hiện thao tác này")
    return current_user
