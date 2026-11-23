import re
from pydantic import field_validator
from datetime import datetime

from pydantic import BaseModel, ConfigDict, EmailStr, field_validator

from app.core.config import settings
from app.models.user import UserRole


def validate_password_strength(password: str) -> str:
    if len(password) < 8:
        raise ValueError("Mật khẩu phải có tối thiểu 8 ký tự")
    if not re.search(r"[A-Za-z]", password) or not re.search(r"\d", password):
        raise ValueError("Mật khẩu phải chứa cả chữ và số")
    if re.search(r"\s", password):
        raise ValueError("Mật khẩu không được chứa khoảng trắng")
    return password


class UserRegisterRequest(BaseModel):
    email: EmailStr
    password: str
    full_name: str
    phone: str | None = None
    user_code: str | None = None
    department: str | None = None

    @field_validator("email")
    @classmethod
    def validate_email_domain(cls, v: str) -> str:
        domain = settings.ALLOWED_EMAIL_DOMAIN
        if not v.lower().endswith(f"@{domain}"):
            raise ValueError(f"Email phải thuộc tên miền @{domain}")
        return v.lower()

    @field_validator("password")
    @classmethod
    def validate_password(cls, v: str) -> str:
        return validate_password_strength(v)

    @field_validator("full_name")
    @classmethod
    def validate_full_name(cls, v: str) -> str:
        v = v.strip()
        if len(v) < 2:
            raise ValueError("Họ và tên tối thiểu 2 ký tự")
        return v

    @field_validator("phone")
    @classmethod
    def validate_phone(cls, v: str | None) -> str | None:
        if v is not None:
            v = v.strip()
        if v and not re.fullmatch(r"0\d{9}", v):
            raise ValueError("Số điện thoại phải gồm 10 chữ số và bắt đầu bằng 0")
        return v


class UserLoginRequest(BaseModel):
    email: EmailStr
    password: str


class RefreshTokenRequest(BaseModel):
    refresh_token: str


class ForgotPasswordRequest(BaseModel):
    email: EmailStr


class VerifyResetCodeRequest(BaseModel):
    email: EmailStr
    code: str


class ResetPasswordRequest(BaseModel):
    reset_token: str
    new_password: str

    @field_validator("new_password")
    @classmethod
    def validate_new_password(cls, v: str) -> str:
        return validate_password_strength(v)


class UserResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    email: str
    full_name: str
    phone: str | None = None
    user_code: str | None = None
    role: UserRole
    department: str | None = None
    avatar_url: str | None = None
    reputation_score: int = 0
    is_verified: bool
    is_active: bool
    created_at: datetime
    updated_at: datetime

    @field_validator("reputation_score", mode="before")
    @classmethod
    def set_reputation_score(cls, v: object) -> int:
        return v if isinstance(v, int) else 0


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    user: UserResponse


class ResetTokenResponse(BaseModel):
    reset_token: str
    token_type: str = "bearer"


class MessageResponse(BaseModel):
    message: str


class VerifyEmailRequest(BaseModel):
    email: EmailStr
    code: str
