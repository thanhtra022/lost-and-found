import os
import sys
from datetime import UTC, datetime, timedelta

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
if sys.platform == "win32":
    try:
        sys.stdout.reconfigure(encoding="utf-8")
        sys.stderr.reconfigure(encoding="utf-8")
    except Exception:
        pass

from sqlalchemy import select

from app.core.config import settings
from app.core.database import SessionLocal
from app.core.security import get_password_hash
from app.models.category import Category
from app.models.location import Location
from app.models.post import Post, PostStatus, PostType
from app.models.post_image import PostImage
from app.models.user import User, UserRole


def seed_database():
    db = SessionLocal()
    try:
        print("[SEED] Bắt đầu khởi tạo dữ liệu mẫu...")

        admin_email = settings.ADMIN_EMAIL
        admin_pwd = settings.ADMIN_PASSWORD
        admin = db.scalar(select(User).where(User.email == admin_email))
        if not admin:
            admin = User(
                email=admin_email,
                password_hash=get_password_hash(admin_pwd),
                full_name="Quản trị viên Cao Thắng",
                role=UserRole.ADMIN,
                is_verified=True,
                is_active=True,
                department="Phòng Công tác Chính trị - Quản lý HSSV",
            )
            db.add(admin)
            db.commit()
            db.refresh(admin)
            print(f"[SEED] Đã tạo Admin: {admin_email}")
        else:
            print(f"[SEED] Admin {admin_email} đã tồn tại.")

        student1 = db.scalar(select(User).where(User.email == "0306211001@caothang.edu.vn"))
        if not student1:
            student1 = User(
                email="0306211001@caothang.edu.vn",
                password_hash=get_password_hash("Student123!"),
                full_name="Quang Dương",
                user_code="0306211001",
                role=UserRole.STUDENT,
                department="Công nghệ Thông tin",
                phone="0901234567",
                is_verified=True,
                is_active=True,
            )
            db.add(student1)
            db.commit()
            db.refresh(student1)

        student2 = db.scalar(select(User).where(User.email == "0306211002@caothang.edu.vn"))
        if not student2:
            student2 = User(
                email="0306211002@caothang.edu.vn",
                password_hash=get_password_hash("Student123!"),
                full_name="Thanh Trà",
                user_code="0306211002",
                role=UserRole.STUDENT,
                department="Điện - Điện tử",
                phone="0907654321",
                is_verified=True,
                is_active=True,
            )
            db.add(student2)
            db.commit()
            db.refresh(student2)

        categories_data = [
            ("Ví", "account_balance_wallet"),
            ("Điện thoại", "smartphone"),
            ("Laptop", "laptop_mac"),
            ("Thẻ SV/Giấy tờ", "badge"),
            ("Chìa khóa", "vpn_key"),
            ("Thẻ xe", "credit_card"),
            ("Balo/Túi", "backpack"),
            ("Sách vở", "menu_book"),
            ("Khác", "category"),
        ]
        created_categories = {}
        for name, icon in categories_data:
            cat = db.scalar(select(Category).where(Category.name == name))
            if not cat:
                cat = Category(name=name, icon=icon)
                db.add(cat)
                db.commit()
                db.refresh(cat)
            created_categories[name] = cat
        print("[SEED] Đã tạo/kiểm tra 9 danh mục.")

        locations_data = [
            ("Tòa A", "Khu hiệu bộ và các phòng học lý thuyết"),
            ("Tòa B", "Khu thực hành vi tính và phòng thí nghiệm"),
            ("Tòa C", "Khu giảng đường chính"),
            ("Tòa D", "Khu phòng học lý thuyết và tự học"),
            ("Tòa E", "Khu khoa Điện - Điện tử"),
            ("Tòa F", "Khu khoa Cơ khí"),
            ("Thư viện", "Tầng 3 Tòa B, khu vực đọc sách và mượn trả tài liệu"),
            ("Căn tin", "Khu vực ăn uống phục vụ sinh viên và giảng viên"),
            ("Nhà giữ xe", "Tầng hầm và bãi xe sinh viên"),
            ("Xưởng", "Khu xưởng thực hành cơ khí, hàn, tiện"),
        ]
        created_locations = {}
        for name, desc in locations_data:
            loc = db.scalar(select(Location).where(Location.name == name))
            if not loc:
                loc = Location(name=name, description=desc)
                db.add(loc)
                db.commit()
                db.refresh(loc)
            created_locations[name] = loc
        print("[SEED] Đã tạo/kiểm tra 10 địa điểm.")

        existing_posts = db.scalars(select(Post)).all()
        if len(existing_posts) < 20:
            posts_seed_data = [
                {
                    "type": PostType.LOST,
                    "title": "Rơi ví nam màu nâu da bò tại Thư viện",
                    "description": "Mình có để quên một chiếc ví da màu nâu tại bàn số 5 khu tự học Thư viện tầng 3. Bên trong có CCCD và thẻ sinh viên mang tên Nguyễn Văn An.",
                    "category": "Ví",
                    "location": "Thư viện",
                    "secret_details": "Bên trong ngăn khóa kéo có 1 tờ tiền 2 đô may mắn",
                    "storage_note": None,
                    "contact_phone": "0901234567",
                    "user_id": student1.id,
                },
                {
                    "type": PostType.FOUND,
                    "title": "Nhặt được chìa khóa xe Honda gắn móc hoạt hình",
                    "description": "Nhặt được chùm chìa khóa xe máy Honda có gắn móc khóa One Piece tại ghế đá sân Tòa A lúc 9h sáng nay.",
                    "category": "Chìa khóa",
                    "location": "Tòa A",
                    "secret_details": "Chìa khóa có vết xước sâu ở cán nhựa đen, kèm 1 thẻ từ thang máy màu xanh",
                    "storage_note": "Gửi tại Phòng Bảo vệ cổng chính Tòa A",
                    "contact_phone": "0907654321",
                    "user_id": student2.id,
                },
                {
                    "type": PostType.FOUND,
                    "title": "Nhặt được Thẻ sinh viên khoa Cơ khí tại Căn tin",
                    "description": "Bạn nào đánh rơi thẻ sinh viên tại bàn ăn Căn tin trưa nay vui lòng liên hệ nhận lại nhé.",
                    "category": "Thẻ SV/Giấy tờ",
                    "location": "Căn tin",
                    "secret_details": "MSSV 0306201088, tên Lê Hoàng Nam",
                    "storage_note": "Đang giữ tại bàn thu ngân Căn tin",
                    "contact_phone": "0988776655",
                    "user_id": admin.id,
                },
                {
                    "type": PostType.LOST,
                    "title": "Quên tai nghe không dây tai Tòa B phòng B302",
                    "description": "Sáng nay học tiết 3-4 phòng B302 mình có để quên hộp tai nghe bluetooth màu trắng trên bàn dãy cuối.",
                    "category": "Khác",
                    "location": "Tòa B",
                    "secret_details": "Hộp tai nghe có dán sticker mèo máy Doraemon",
                    "storage_note": None,
                    "contact_phone": "0901234567",
                    "user_id": student1.id,
                },
                {
                    "type": PostType.FOUND,
                    "title": "Nhặt được Balo màu xám hiệu Mikkor ở Nhà giữ xe",
                    "description": "Nhặt được balo xám treo quên trên xe Wave Alpha tại khu B Nhà giữ xe lúc 11h30 trưa.",
                    "category": "Balo/Túi",
                    "location": "Nhà giữ xe",
                    "secret_details": "Trong balo có 1 tập vở ghi môn Lập trình Web và 1 chuột máy tính Logitech",
                    "storage_note": "Gửi tại phòng quản lý bãi giữ xe",
                    "contact_phone": "0907654321",
                    "user_id": student2.id,
                },
                {
                    "type": PostType.LOST,
                    "title": "Mất thẻ giữ xe tháng tại sảnh Tòa C",
                    "description": "Trong lúc di chuyển từ Tòa C sang Tòa D mình làm rơi mất thẻ xe số thẻ đuôi 452.",
                    "category": "Thẻ xe",
                    "location": "Tòa C",
                    "secret_details": "Thẻ xe bị nứt nhẹ góc phải",
                    "storage_note": None,
                    "contact_phone": "0911223344",
                    "user_id": student1.id,
                },
                {
                    "type": PostType.FOUND,
                    "title": "Nhặt được máy tính Casio fx-580VN X ở Tòa D phòng D201",
                    "description": "Sau giờ thi Toán cao cấp tại phòng D201 có bạn để quên máy tính Casio trên bục giảng.",
                    "category": "Khác",
                    "location": "Tòa D",
                    "secret_details": "Nắp máy tính có viết chữ bút dạ mờ 'K21'",
                    "storage_note": "Đang gửi văn phòng khoa Cơ bản",
                    "contact_phone": "0933445566",
                    "user_id": admin.id,
                },
                {
                    "type": PostType.LOST,
                    "title": "Để quên áo khoác dù xanh đen tại Xưởng thực hành",
                    "description": "Chiều hôm qua làm bài tập thực hành nguội tại Xưởng mình có cởi áo khoác treo trên giá và quên mang về.",
                    "category": "Khác",
                    "location": "Xưởng",
                    "secret_details": "Túi áo bên trong có 1 que kẹo mút chưa bóc",
                    "storage_note": None,
                    "contact_phone": "0901234567",
                    "user_id": student1.id,
                },
                {
                    "type": PostType.FOUND,
                    "title": "Nhặt được điện thoại Samsung màu đen tại Tòa E",
                    "description": "Điện thoại Samsung màn hình vỡ nhẹ góc trên nhặt được ở ghế chờ tầng trệt Tòa E.",
                    "category": "Điện thoại",
                    "location": "Tòa E",
                    "secret_details": "Hình nền khóa là hình chú cún Golden Retriever",
                    "storage_note": "Gửi phòng văn thư Tòa E",
                    "contact_phone": "0907654321",
                    "user_id": student2.id,
                },
                {
                    "type": PostType.LOST,
                    "title": "Rơi kính cận gọng kim loại tròn tại Tòa F",
                    "description": "Mình làm rơi hộp kính màu đen bên trong có kính cận khoảng 3 độ tại cầu thang bộ Tòa F.",
                    "category": "Khác",
                    "location": "Tòa F",
                    "secret_details": "Khăn lau kính màu vàng có in chữ tiệm kính Sài Gòn",
                    "storage_note": None,
                    "contact_phone": "0901234567",
                    "user_id": student1.id,
                },
                {
                    "type": PostType.FOUND,
                    "title": "Nhặt được giáo trình Vẽ kỹ thuật tại Thư viện",
                    "description": "Một cuốn giáo trình Vẽ kỹ thuật dày để quên tại bàn số 12 Thư viện chiều qua.",
                    "category": "Sách vở",
                    "location": "Thư viện",
                    "secret_details": "Trang bìa lót có ghi số điện thoại người mượn bút chì",
                    "storage_note": "Gửi lại quầy thủ thư",
                    "contact_phone": "0988776655",
                    "user_id": admin.id,
                },
                {
                    "type": PostType.LOST,
                    "title": "Rơi củ sạc nhanh 65W màu vàng tại Căn tin",
                    "description": "Trưa nay sạc laptop ở góc ổ điện Căn tin xong mình vội lên lớp quên rút củ sạc.",
                    "category": "Laptop",
                    "location": "Căn tin",
                    "secret_details": "Củ sạc hãng Baseus có dây cáp bọc dù màu đen",
                    "storage_note": None,
                    "contact_phone": "0907654321",
                    "user_id": student2.id,
                },
                {
                    "type": PostType.FOUND,
                    "title": "Nhặt được chuột không dây Logitech màu xám tại Tòa B",
                    "description": "Phòng thực hành B204 có bạn để quên chuột máy tính trên bàn máy số 15.",
                    "category": "Laptop",
                    "location": "Tòa B",
                    "secret_details": "Mặt đáy chuột mất nắp đậy pin",
                    "storage_note": "Gửi lại thầy phụ trách phòng máy",
                    "contact_phone": "0911223344",
                    "user_id": admin.id,
                },
                {
                    "type": PostType.LOST,
                    "title": "Đánh rơi căn cước công dân và thẻ ngân hàng tại Nhà giữ xe",
                    "description": "Lúc rút ví quẹt thẻ xe ở cổng ra mình sơ ý làm rơi giấy tờ tùy thân tên Nguyễn Văn An.",
                    "category": "Thẻ SV/Giấy tờ",
                    "location": "Nhà giữ xe",
                    "secret_details": "Thẻ ngân hàng Agribank màu xanh lá",
                    "storage_note": None,
                    "contact_phone": "0901234567",
                    "user_id": student1.id,
                },
                {
                    "type": PostType.FOUND,
                    "title": "Nhặt được bình giữ nhiệt Lock&Lock màu bạc ở Tòa C",
                    "description": "Bình nước giữ nhiệt 500ml để quên ở hành lang lầu 2 Tòa C gần phòng C205.",
                    "category": "Khác",
                    "location": "Tòa C",
                    "secret_details": "Đáy bình có vết móp nhẹ do va đập",
                    "storage_note": "Gửi lại văn phòng khoa",
                    "contact_phone": "0907654321",
                    "user_id": student2.id,
                },
                {
                    "type": PostType.LOST,
                    "title": "Mất sổ tay ghi chép thực tập xưởng tại Xưởng",
                    "description": "Cuốn sổ bìa da màu đen ghi chép số đo tiện phay rất quan trọng đối với đồ án của mình.",
                    "category": "Sách vở",
                    "location": "Xưởng",
                    "secret_details": "Trang đầu tiên có kẹp 1 tấm vé xe buýt số 01",
                    "storage_note": None,
                    "contact_phone": "0901234567",
                    "user_id": student1.id,
                },
                {
                    "type": PostType.FOUND,
                    "title": "Nhặt được đồng hồ đeo tay Casio dây kim loại tại Tòa D",
                    "description": "Đồng hồ nam rơi tại bồn rửa tay nhà vệ sinh nam tầng 1 Tòa D.",
                    "category": "Khác",
                    "location": "Tòa D",
                    "secret_details": "Mặt số màu xanh dương, mặt kính hơi xước",
                    "storage_note": "Gửi tại Phòng Công tác HSSV",
                    "contact_phone": "0988776655",
                    "user_id": admin.id,
                },
                {
                    "type": PostType.LOST,
                    "title": "Bỏ quên ô (dù) gấp màu đen tại sảnh Tòa A",
                    "description": "Hôm qua trời mưa mình có để cây dù cán cong ở giá để dù sảnh Tòa A và ra về quên lấy.",
                    "category": "Khác",
                    "location": "Tòa A",
                    "secret_details": "Cán dù có quấn một đoạn băng keo đen",
                    "storage_note": None,
                    "contact_phone": "0907654321",
                    "user_id": student2.id,
                },
                {
                    "type": PostType.FOUND,
                    "title": "Nhặt được thẻ xe tháng sinh viên tại Tòa F",
                    "description": "Thẻ xe rơi ở bậc tam cấp Tòa F lúc tan trường buổi trưa.",
                    "category": "Thẻ xe",
                    "location": "Tòa F",
                    "secret_details": "Số thẻ xe là 1098, dán hình sticker cờ đỏ",
                    "storage_note": "Gửi tại bác bảo vệ Tòa F",
                    "contact_phone": "0911223344",
                    "user_id": admin.id,
                },
                {
                    "type": PostType.LOST,
                    "title": "Thất lạc túi đựng hồ sơ màu xanh lá tại Tòa E",
                    "description": "Bên trong có bảng điểm và một số bản vẽ mạch điện tử của khoa Điện.",
                    "category": "Thẻ SV/Giấy tờ",
                    "location": "Tòa E",
                    "secret_details": "Có đề tên lớp CD ĐTT 22A",
                    "storage_note": None,
                    "contact_phone": "0901234567",
                    "user_id": student1.id,
                },
            ]

            now = datetime.now(UTC)
            for i, p_data in enumerate(posts_seed_data):
                event_time = now - timedelta(days=i, hours=i * 2)
                post = Post(
                    user_id=p_data["user_id"],
                    type=p_data["type"],
                    title=p_data["title"],
                    description=p_data["description"],
                    category_id=created_categories[p_data["category"]].id,
                    location_id=created_locations[p_data["location"]].id,
                    event_time=event_time,
                    storage_note=p_data["storage_note"],
                    contact_phone=p_data["contact_phone"],
                    secret_details=p_data["secret_details"],
                    status=PostStatus.APPROVED,
                    created_at=event_time,
                )
                db.add(post)
                db.commit()
                db.refresh(post)

                img = PostImage(
                    post_id=post.id,
                    url="https://images.unsplash.com/photo-1544816155-12df9643f363?auto=format&fit=crop&w=600&q=80",
                    public_id=f"lostfound/sample_seed_{post.id}",
                    sort_order=0,
                )
                db.add(img)
                db.commit()

            print("[SEED] Đã tạo thành công 20 bài đăng mẫu status APPROVED.")
        else:
            print(f"[SEED] Đã có {len(existing_posts)} bài đăng trong cơ sở dữ liệu.")

        print("[SEED] Hoàn tất seed dữ liệu thành công!")

    except Exception as e:
        db.rollback()
        print(f"[SEED ERROR] Lỗi khi seed dữ liệu: {e}")
        raise e
    finally:
        db.close()


if __name__ == "__main__":
    seed_database()
