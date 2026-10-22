import enum

from sqlalchemy import Column, DateTime, ForeignKey, Integer, String, Text, func
from sqlalchemy.orm import relationship

from database import Base


class PostType(str, enum.Enum):
    LOST = "lost"    # Báo mất đồ
    FOUND = "found"  # Nhặt được đồ


class PostStatus(str, enum.Enum):
    PENDING = "pending"    # Chờ admin duyệt
    APPROVED = "approved"  # Đã duyệt, hiển thị công khai
    RESOLVED = "resolved"  # Đã trả / đã giải quyết
    REJECTED = "rejected"  # Bị từ chối (kèm lý do)
    HIDDEN = "hidden"      # Bị ẩn do vi phạm


class Post(Base):
    __tablename__ = "posts"

    id = Column(Integer, primary_key=True, index=True)
    title = Column(String(200), nullable=False)
    description = Column(Text, nullable=True)
    type = Column(String(10), nullable=False, index=True)
    status = Column(String(20), nullable=False, index=True,
                    default=PostStatus.PENDING.value, server_default=PostStatus.PENDING.value)
    secret_details = Column(Text, nullable=True)
    rejected_reason = Column(String(255), nullable=True)
    image_url = Column(String(255), nullable=True)
    image_public_id = Column(String(255), nullable=True)

    user_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    category_id = Column(Integer, ForeignKey("categories.id"), nullable=False)
    location_id = Column(Integer, ForeignKey("locations.id"), nullable=False)

    created_at = Column(DateTime, nullable=False, server_default=func.now(), index=True)

    author = relationship("User", back_populates="posts")
    category = relationship("Category", back_populates="posts")
    location = relationship("Location", back_populates="posts")