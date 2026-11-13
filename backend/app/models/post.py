from __future__ import annotations

import enum
from datetime import datetime
from typing import TYPE_CHECKING

from sqlalchemy import Boolean, DateTime, Enum, ForeignKey, Index, Integer, String, Text, func
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.core.database import Base

if TYPE_CHECKING:
    from app.models.category import Category
    from app.models.claim_request import ClaimRequest
    from app.models.location import Location
    from app.models.post_bookmark import PostBookmark
    from app.models.post_comment import PostComment
    from app.models.post_image import PostImage
    from app.models.post_report import PostReport
    from app.models.user import User


class PostType(str, enum.Enum):
    LOST = "lost"
    FOUND = "found"


class PostStatus(str, enum.Enum):
    PENDING = "pending"
    APPROVED = "approved"
    REJECTED = "rejected"
    RESOLVED = "resolved"
    CLOSED = "closed"
    ARCHIVED = "archived"
    HANDOVER_PENDING = "handover_pending"


class Post(Base):
    __tablename__ = "posts"
    __table_args__ = (Index("ix_posts_feed_filter", "status", "type", "category_id", "location_id", "created_at"),)

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True, index=True)
    user_id: Mapped[int] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    type: Mapped[PostType] = mapped_column(Enum(PostType), nullable=False, index=True)
    title: Mapped[str] = mapped_column(String(150), nullable=False)
    description: Mapped[str] = mapped_column(Text, nullable=False)
    category_id: Mapped[int] = mapped_column(ForeignKey("categories.id"), nullable=False, index=True)
    location_id: Mapped[int] = mapped_column(ForeignKey("locations.id"), nullable=False, index=True)
    event_time: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    storage_note: Mapped[str | None] = mapped_column(String(255), nullable=True)
    contact_phone: Mapped[str | None] = mapped_column(String(20), nullable=True)
    secret_details: Mapped[str | None] = mapped_column(Text, nullable=True)
    is_handed_to_office: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    handed_over_office_name: Mapped[str | None] = mapped_column(String(255), nullable=True)
    report_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    status: Mapped[PostStatus] = mapped_column(Enum(PostStatus), default=PostStatus.PENDING, nullable=False, index=True)
    reject_reason: Mapped[str | None] = mapped_column(String(500), nullable=True)
    bumped_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    archived_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False
    )

    author: Mapped[User] = relationship("User", back_populates="posts")
    category: Mapped[Category] = relationship("Category", back_populates="posts")
    location: Mapped[Location] = relationship("Location", back_populates="posts")
    images: Mapped[list[PostImage]] = relationship(
        "PostImage", back_populates="post", cascade="all, delete-orphan", order_by="PostImage.sort_order"
    )
    claim_requests: Mapped[list[ClaimRequest]] = relationship(
        "ClaimRequest", back_populates="post", cascade="all, delete-orphan"
    )
    comments: Mapped[list[PostComment]] = relationship(
        "PostComment", back_populates="post", cascade="all, delete-orphan", order_by="PostComment.created_at.desc()"
    )
    bookmarks: Mapped[list[PostBookmark]] = relationship(
        "PostBookmark", back_populates="post", cascade="all, delete-orphan"
    )
    reports: Mapped[list[PostReport]] = relationship("PostReport", back_populates="post", cascade="all, delete-orphan")
