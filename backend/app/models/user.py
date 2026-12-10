from __future__ import annotations

import enum
from datetime import datetime
from typing import TYPE_CHECKING

from sqlalchemy import Boolean, DateTime, Enum, Integer, String, func
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.core.database import Base

if TYPE_CHECKING:
    from app.models.claim_request import ClaimRequest
    from app.models.email_otp import EmailOtp
    from app.models.notification import Notification
    from app.models.post import Post
    from app.models.post_bookmark import PostBookmark
    from app.models.post_comment import PostComment
    from app.models.post_report import PostReport
    from app.models.refresh_token import RefreshToken


class UserRole(str, enum.Enum):
    STUDENT = "student"
    LECTURER = "lecturer"
    ADMIN = "admin"


class User(Base):
    __tablename__ = "users"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True, index=True)
    email: Mapped[str] = mapped_column(String(255), unique=True, index=True, nullable=False)
    password_hash: Mapped[str] = mapped_column(String(255), nullable=False)
    full_name: Mapped[str] = mapped_column(String(100), nullable=False)
    phone: Mapped[str | None] = mapped_column(String(20), nullable=True)
    user_code: Mapped[str | None] = mapped_column(String(50), unique=True, index=True, nullable=True)
    role: Mapped[UserRole] = mapped_column(Enum(UserRole), default=UserRole.STUDENT, nullable=False, index=True)
    department: Mapped[str | None] = mapped_column(String(100), nullable=True)
    avatar_url: Mapped[str | None] = mapped_column(String(500), nullable=True)
    reputation_score: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    is_verified: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)

    failed_login_attempts: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    lockout_until: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True),
        nullable=True,
    )

    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False
    )

    posts: Mapped[list[Post]] = relationship("Post", back_populates="author", cascade="all, delete-orphan")
    refresh_tokens: Mapped[list[RefreshToken]] = relationship(
        "RefreshToken", back_populates="user", cascade="all, delete-orphan"
    )
    email_otps: Mapped[list[EmailOtp]] = relationship("EmailOtp", back_populates="user", cascade="all, delete-orphan")
    claims: Mapped[list[ClaimRequest]] = relationship(
        "ClaimRequest", foreign_keys="ClaimRequest.claimant_id", back_populates="claimant", cascade="all, delete-orphan"
    )
    comments: Mapped[list[PostComment]] = relationship(
        "PostComment", back_populates="user", cascade="all, delete-orphan"
    )
    bookmarks: Mapped[list[PostBookmark]] = relationship(
        "PostBookmark", back_populates="user", cascade="all, delete-orphan"
    )
    notifications: Mapped[list[Notification]] = relationship(
        "Notification", back_populates="user", cascade="all, delete-orphan"
    )
    reports: Mapped[list[PostReport]] = relationship(
        "PostReport", back_populates="reporter", cascade="all, delete-orphan"
    )
