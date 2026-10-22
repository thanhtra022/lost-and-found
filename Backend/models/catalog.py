from sqlalchemy import Column, Integer, String
from sqlalchemy.orm import relationship

from database import Base


class Category(Base):
    """Danh mục đồ vật (Ví, Điện thoại, Thẻ xe...)."""
    __tablename__ = "categories"

    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(100), nullable=False, unique=True)
    icon = Column(String(255), nullable=True)

    posts = relationship("Post", back_populates="category")


class Location(Base):
    """Địa điểm trong trường (Khu A, Khu F, Thư viện, Xưởng...)."""
    __tablename__ = "locations"

    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(100), nullable=False, unique=True)

    posts = relationship("Post", back_populates="location")