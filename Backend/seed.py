from sqlalchemy import select

import models  # noqa: F401
from database import SessionLocal
from models import Category, Location

CATEGORIES = [
    ("Ví / Bóp", "wallet"), ("Điện thoại", "smartphone"), ("Thẻ sinh viên / Thẻ xe", "badge"),
    ("Chìa khóa", "key"), ("Laptop / Máy tính bảng", "laptop"), ("Sách vở / Tài liệu", "book"),
    ("Túi xách / Ba lô", "backpack"), ("Quần áo / Phụ kiện", "checkroom"), ("Khác", "category"),
]
LOCATIONS = [
    "Khu A", "Khu B", "Khu C", "Khu F", "Thư viện", "Căng tin",
    "Xưởng thực hành", "Nhà giữ xe", "Sân trường",
]


def main() -> None:
    with SessionLocal() as db:
        for name, icon in CATEGORIES:
            if not db.scalar(select(Category).where(Category.name == name)):
                db.add(Category(name=name, icon=icon))
        for name in LOCATIONS:
            if not db.scalar(select(Location).where(Location.name == name)):
                db.add(Location(name=name))
        db.commit()
        print("Da nap danh muc va dia diem.")


if __name__ == "__main__":
    main()