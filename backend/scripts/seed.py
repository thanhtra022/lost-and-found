import argparse
import os
import sys
from datetime import UTC, datetime, timedelta
from urllib.parse import urlparse

BACKEND_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, BACKEND_DIR)
os.chdir(BACKEND_DIR)

if sys.platform == "win32":
    try:
        sys.stdout.reconfigure(encoding="utf-8")
        sys.stderr.reconfigure(encoding="utf-8")
    except Exception:
        pass

import cloudinary
import cloudinary.uploader
from sqlalchemy import func, select, text

from app.core.config import settings
from app.core.database import SessionLocal
from app.core.security import get_password_hash
from app.models.category import Category
from app.models.claim_request import ClaimRequest, ClaimStatus
from app.models.location import Location
from app.models.notification import Notification
from app.models.post import Post, PostStatus, PostType
from app.models.post_bookmark import PostBookmark
from app.models.post_comment import PostComment
from app.models.post_image import PostImage
from app.models.post_report import PostReport, ReportReason, ReportStatus
from app.models.user import User, UserRole

SEED_IMAGE_FILES = [
    "smartkey.jpg",
    "mockhoa.jpg",
    "vi.jpg",
    "balo.jpg",
    "dongho.jpg",
    "locknlock.jpg",
    "casio.jpg",
]

# URL ảnh mẫu đã tải sẵn lên Cloudinary (dùng dự phòng khi máy chưa cấu hình Cloudinary API key)
FALLBACK_CLOUDINARY_IMAGES: dict[str, dict[str, str]] = {
    "balo.jpg": {
        "url": "https://res.cloudinary.com/dyqf0yvma/image/upload/v1795993223/lostfound/seed/balo.webp",
        "public_id": "lostfound/seed/balo",
    },
    "casio.jpg": {
        "url": "https://res.cloudinary.com/dyqf0yvma/image/upload/v1795993226/lostfound/seed/casio.webp",
        "public_id": "lostfound/seed/casio",
    },
    "dongho.jpg": {
        "url": "https://res.cloudinary.com/dyqf0yvma/image/upload/v1795993225/lostfound/seed/dongho.webp",
        "public_id": "lostfound/seed/dongho",
    },
    "locknlock.jpg": {
        "url": "https://res.cloudinary.com/dyqf0yvma/image/upload/v1795993225/lostfound/seed/locknlock.webp",
        "public_id": "lostfound/seed/locknlock",
    },
    "mockhoa.jpg": {
        "url": "https://res.cloudinary.com/dyqf0yvma/image/upload/v1795993221/lostfound/seed/mockhoa.webp",
        "public_id": "lostfound/seed/mockhoa",
    },
    "smartkey.jpg": {
        "url": "https://res.cloudinary.com/dyqf0yvma/image/upload/v1795993220/lostfound/seed/smartkey.webp",
        "public_id": "lostfound/seed/smartkey",
    },
    "vi.jpg": {
        "url": "https://res.cloudinary.com/dyqf0yvma/image/upload/v1795993222/lostfound/seed/vi.webp",
        "public_id": "lostfound/seed/vi",
    },
}

TABLES_TO_TRUNCATE = [
    "comment_reports",
    "post_reports",
    "post_bookmarks",
    "post_comments",
    "claim_requests",
    "post_images",
    "notifications",
    "email_otps",
    "refresh_tokens",
    "posts",
    "locations",
    "categories",
    "users",
]


def configure_cloudinary() -> bool:
    cloud_name = settings.CLOUDINARY_CLOUD_NAME
    api_key = settings.CLOUDINARY_API_KEY
    api_secret = settings.CLOUDINARY_API_SECRET

    if not (cloud_name and api_key and api_secret) and settings.CLOUDINARY_URL:
        parsed = urlparse(settings.CLOUDINARY_URL)
        cloud_name = parsed.hostname or ""
        api_key = parsed.username or ""
        api_secret = parsed.password or ""

    if not (cloud_name and api_key and api_secret):
        return False

    cloudinary.config(
        cloud_name=cloud_name,
        api_key=api_key,
        api_secret=api_secret,
        secure=True,
    )
    return True


def upload_seed_images() -> dict[str, dict[str, str]]:
    seed_dir = os.path.join(BACKEND_DIR, "seed_images")
    has_local_images = os.path.isdir(seed_dir) and any(
        os.path.isfile(os.path.join(seed_dir, filename)) for filename in SEED_IMAGE_FILES
    )
    if not has_local_images or not configure_cloudinary():
        return dict(FALLBACK_CLOUDINARY_IMAGES)

    uploaded: dict[str, dict[str, str]] = {}
    for filename in SEED_IMAGE_FILES:
        file_path = os.path.join(seed_dir, filename)
        if not os.path.isfile(file_path):
            uploaded[filename] = FALLBACK_CLOUDINARY_IMAGES[filename]
            continue

        stem = os.path.splitext(filename)[0]
        public_id = f"lostfound/seed/{stem}"
        try:
            result = cloudinary.uploader.upload(
                file_path,
                public_id=public_id,
                overwrite=True,
                invalidate=True,
                format="webp",
                quality="auto",
            )
            secure_url = result.get("secure_url")
            actual_public_id = result.get("public_id")
            if not secure_url or not actual_public_id:
                raise RuntimeError(f"Phản hồi Cloudinary không hợp lệ: {result}")

            uploaded[filename] = {
                "url": secure_url,
                "public_id": actual_public_id,
            }
        except Exception:
            uploaded[filename] = FALLBACK_CLOUDINARY_IMAGES[filename]

    return uploaded


def reset_database(db) -> None:
    db.execute(text("SET FOREIGN_KEY_CHECKS = 0"))
    try:
        for table in TABLES_TO_TRUNCATE:
            db.execute(text(f"TRUNCATE TABLE {table}"))
    finally:
        db.execute(text("SET FOREIGN_KEY_CHECKS = 1"))
    db.commit()


def seed_database(reset: bool = False) -> None:
    db = SessionLocal()
    try:
        if reset:
            reset_database(db)

        if db.scalar(select(func.count(Post.id))) > 0 and not reset:
            print("[SEED] Cơ sở dữ liệu đã có bài viết. Chạy lại với cờ --reset để khởi tạo mới hoàn toàn.")
            return

        uploaded_images = upload_seed_images()

        # 1. Tài khoản người dùng (1 Admin + 4 Sinh viên CNTT)
        users_data = [
            {
                "key": "admin",
                "email": "admin@caothang.edu.vn",
                "password": "caothang123",
                "full_name": "Quản trị viên Cao Thắng",
                "user_code": None,
                "role": UserRole.ADMIN,
                "department": "Phòng Công tác Chính trị - Quản lý HSSV",
                "phone": "02838212868",
                "reputation_score": 0,
            },
            {
                "key": "tra",
                "email": "0306231342@caothang.edu.vn",
                "password": "caothang123",
                "full_name": "Trần Thanh Trà",
                "user_code": "0306231342",
                "role": UserRole.STUDENT,
                "department": "Khoa Công nghệ Thông tin",
                "phone": "0908342112",
                "reputation_score": 20,
            },
            {
                "key": "quang",
                "email": "0306231327@caothang.edu.vn",
                "password": "caothang123",
                "full_name": "Dương Kỳ Quang",
                "user_code": "0306231327",
                "role": UserRole.STUDENT,
                "department": "Khoa Công nghệ Thông tin",
                "phone": "0907327419",
                "reputation_score": 0,
            },
            {
                "key": "thinh",
                "email": "0306231337@caothang.edu.vn",
                "password": "caothang123",
                "full_name": "Nguyễn Trường Thịnh",
                "user_code": "0306231337",
                "role": UserRole.STUDENT,
                "department": "Khoa Công nghệ Thông tin",
                "phone": "0913337825",
                "reputation_score": 10,
            },
            {
                "key": "truong",
                "email": "0306231347@caothang.edu.vn",
                "password": "caothang123",
                "full_name": "Nguyễn Đình Trường",
                "user_code": "0306231347",
                "role": UserRole.STUDENT,
                "department": "Khoa Công nghệ Thông tin",
                "phone": "0934347621",
                "reputation_score": 0,
            },
        ]

        users: dict[str, User] = {}
        for u in users_data:
            obj = db.scalar(select(User).where(User.email == u["email"]))
            if not obj:
                obj = User(
                    email=u["email"],
                    password_hash=get_password_hash(u["password"]),
                    full_name=u["full_name"],
                    user_code=u["user_code"],
                    role=u["role"],
                    department=u["department"],
                    phone=u["phone"],
                    reputation_score=u["reputation_score"],
                    is_verified=True,
                    is_active=True,
                )
                db.add(obj)
                db.flush()
            users[u["key"]] = obj
        db.commit()

        # 2. Danh mục đồ vật (7 danh mục)
        categories_data = [
            ("Thẻ SV / Giấy tờ", "badge"),
            ("Thiết bị điện tử", "smartphone"),
            ("Ví tiền / Túi xách", "account_balance_wallet"),
            ("Chìa khóa", "vpn_key"),
            ("Đồ dùng học tập", "menu_book"),
            ("Đồ dùng cá nhân", "watch"),
            ("Khác", "category"),
        ]
        categories: dict[str, Category] = {}
        for name, icon in categories_data:
            cat = db.scalar(select(Category).where(Category.name == name))
            if not cat:
                cat = Category(name=name, icon=icon)
                db.add(cat)
                db.flush()
            categories[name] = cat
        db.commit()

        # 3. Địa điểm trong trường (7 địa điểm)
        locations_data = [
            ("Tòa A", "Khu hiệu bộ, văn phòng Đoàn - Hội và giảng đường chính"),
            ("Tòa B", "Khu phòng học lý thuyết và phòng thực hành Công nghệ Thông tin"),
            ("Tòa C", "Khu giảng đường và phòng học chuyên ngành"),
            ("Tòa E", "Khu học tập và thực hành Khoa Điện - Điện tử"),
            ("Tòa F", "Khu giảng đường, xưởng và phòng thực hành Khoa Cơ khí"),
            ("Căn tin Nhà F", "Khu vực ăn uống và nghỉ trưa tại Tòa F"),
            ("Căn tin Nhà B", "Khu vực ăn uống và tự học sinh viên tại Tòa B"),
        ]
        locations: dict[str, Location] = {}
        for name, desc in locations_data:
            loc = db.scalar(select(Location).where(Location.name == name))
            if not loc:
                loc = Location(name=name, description=desc)
                db.add(loc)
                db.flush()
            locations[name] = loc
        db.commit()

        # 4. Bài đăng (17 bài: 10 APPROVED, 2 PENDING, 1 HANDOVER_PENDING, 3 RESOLVED, 1 REJECTED)
        now = datetime.now(UTC).replace(microsecond=0)
        posts_data = [
            # --- 10 bài APPROVED (5 FOUND có ảnh thật + 5 LOST) ---
            {
                "key": "found_smartkey",
                "type": PostType.FOUND,
                "status": PostStatus.APPROVED,
                "author": "quang",
                "title": "Nhặt được chùm chìa khóa Smartkey Honda tại sảnh Tòa A",
                "description": "Sáng nay lúc 7h45 mình nhặt được một chùm chìa khóa Smartkey xe Honda kèm chìa khóa cơ Việt Tiệp tại ghế đá sảnh Tòa A.",
                "category": "Chìa khóa",
                "location": "Tòa A",
                "secret_details": "Chìa khóa gắn cùng một thẻ nhựa màu xanh nhạt và móc inox tròn",
                "storage_note": None,
                "contact_phone": users["quang"].phone,
                "image": "smartkey.jpg",
                "report_count": 0,
                "reject_reason": None,
                "hours_ago": 3,
            },
            {
                "key": "lost_locknlock",
                "type": PostType.LOST,
                "status": PostStatus.APPROVED,
                "author": "tra",
                "title": "Quên bình giữ nhiệt Lock&Lock màu xanh dương ở Tòa B",
                "description": "Học xong tiết thực hành tại Tòa B chiều qua mình để quên bình giữ nhiệt Lock&Lock màu xanh dương dưới hộc bàn dãy giữa.",
                "category": "Đồ dùng cá nhân",
                "location": "Tòa B",
                "secret_details": "Dưới đáy bình có dán nhãn tên viết tắt T.T.T bằng bút mực đen",
                "storage_note": None,
                "contact_phone": users["tra"].phone,
                "image": "locknlock.jpg",
                "report_count": 0,
                "reject_reason": None,
                "hours_ago": 7,
            },
            {
                "key": "found_balo",
                "type": PostType.FOUND,
                "status": PostStatus.APPROVED,
                "author": "thinh",
                "title": "Nhặt được balo MSI màu xám đen tại hành lang Tòa B",
                "description": "Sau giờ học ca sáng ở Tòa B mình thấy một chiếc balo laptop MSI màu xám đen bỏ quên trên ghế chờ ngoài hành lang.",
                "category": "Ví tiền / Túi xách",
                "location": "Tòa B",
                "secret_details": "Bên trong ngăn chính có sạc laptop chân tròn và cuốn giáo trình Nhập môn Lập trình",
                "storage_note": None,
                "contact_phone": users["thinh"].phone,
                "image": "balo.jpg",
                "report_count": 0,
                "reject_reason": None,
                "hours_ago": 12,
            },
            {
                "key": "lost_student_card",
                "type": PostType.LOST,
                "status": PostStatus.APPROVED,
                "author": "truong",
                "title": "Rơi thẻ sinh viên Khoa CNTT tại khu vực Căn tin Nhà F",
                "description": "Trưa nay lúc mua cơm ở Căn tin Nhà F mình sơ ý làm rơi thẻ sinh viên cùng thẻ ngân hàng trong bao đựng thẻ nhựa trong.",
                "category": "Thẻ SV / Giấy tờ",
                "location": "Căn tin Nhà F",
                "secret_details": "Thẻ sinh viên mang tên Nguyễn Đình Trường, mã số 0306231347",
                "storage_note": None,
                "contact_phone": users["truong"].phone,
                "image": None,
                "report_count": 0,
                "reject_reason": None,
                "hours_ago": 18,
            },
            {
                "key": "found_wallet",
                "type": PostType.FOUND,
                "status": PostStatus.APPROVED,
                "author": "truong",
                "title": "Nhặt được ví da màu nâu ở dãy bàn tự học Tòa C",
                "description": "Đầu giờ chiều mình nhặt được một chiếc ví da nam màu nâu bị rơi dưới chân bàn khu vực phòng học Tòa C, còn nguyên giấy tờ bên trong.",
                "category": "Ví tiền / Túi xách",
                "location": "Tòa C",
                "secret_details": "Trong ví có thẻ BHYT và giấy phép lái xe hạng A1 mang tên Nguyễn Văn Minh",
                "storage_note": None,
                "contact_phone": users["truong"].phone,
                "image": "vi.jpg",
                "report_count": 0,
                "reject_reason": None,
                "hours_ago": 24,
            },
            {
                "key": "lost_earbuds",
                "type": PostType.LOST,
                "status": PostStatus.APPROVED,
                "author": "truong",
                "title": "Để quên hộp tai nghe không dây màu trắng tại Tòa E",
                "description": "Tiết thực hành sáng qua ở Tòa E mình có đặt hộp tai nghe bluetooth trên bàn rồi ra về quên mang theo.",
                "category": "Thiết bị điện tử",
                "location": "Tòa E",
                "secret_details": "Mặt sau hộp sạc có vết trầy nhẹ và dán tem bảo hành nhỏ màu bạc",
                "storage_note": None,
                "contact_phone": users["truong"].phone,
                "image": None,
                "report_count": 0,
                "reject_reason": None,
                "hours_ago": 30,
            },
            {
                "key": "found_watch",
                "type": PostType.FOUND,
                "status": PostStatus.APPROVED,
                "author": "tra",
                "title": "Nhặt được đồng hồ Casio mặt vuông dây da nâu tại Tòa F",
                "description": "Cuối buổi học thực hành ở Tòa F mình nhặt được chiếc đồng hồ Casio dây da màu nâu rơi gần khu vực cầu thang bộ.",
                "category": "Đồ dùng cá nhân",
                "location": "Tòa F",
                "secret_details": "Mặt lưng đồng hồ có khắc ký hiệu nhỏ và dây da gài ở nấc lỗ thứ ba",
                "storage_note": None,
                "contact_phone": users["tra"].phone,
                "image": "dongho.jpg",
                "report_count": 0,
                "reject_reason": None,
                "hours_ago": 36,
            },
            {
                "key": "lost_parking_card",
                "type": PostType.LOST,
                "status": PostStatus.APPROVED,
                "author": "thinh",
                "title": "Mất thẻ gửi xe tháng và CCCD gắn chip tại Căn tin Nhà B",
                "description": "Khoảng 10h sáng nay lúc ngồi uống nước ở Căn tin Nhà B mình làm rơi thẻ giữ xe tháng kèm CCCD kẹp chung trong ví nhựa nhỏ.",
                "category": "Thẻ SV / Giấy tờ",
                "location": "Căn tin Nhà B",
                "secret_details": "Thẻ giữ xe tháng số đuôi 734, mặt sau dán sticker màu cam",
                "storage_note": None,
                "contact_phone": users["thinh"].phone,
                "image": None,
                "report_count": 0,
                "reject_reason": None,
                "hours_ago": 44,
            },
            {
                "key": "found_casio",
                "type": PostType.FOUND,
                "status": PostStatus.APPROVED,
                "author": "truong",
                "title": "Nhặt được máy tính Casio fx-580VN X màu hồng tại Tòa C",
                "description": "Sau ca kiểm tra giữa kỳ tại giảng đường Tòa C có bạn để quên máy tính Casio fx-580VN X màu hồng ở dãy bàn gần cửa sổ.",
                "category": "Đồ dùng học tập",
                "location": "Tòa C",
                "secret_details": "Mặt trong nắp trượt có ghi công thức lượng giác bằng bút chì",
                "storage_note": None,
                "contact_phone": users["truong"].phone,
                "image": "casio.jpg",
                "report_count": 1,
                "reject_reason": None,
                "hours_ago": 52,
            },
            {
                "key": "lost_powerbank",
                "type": PostType.LOST,
                "status": PostStatus.APPROVED,
                "author": "quang",
                "title": "Quên sạc dự phòng 10000mAh và cáp Type-C tại Tòa A",
                "description": "Chiều thứ Sáu ngồi ôn bài ở sảnh tầng trệt Tòa A mình cắm sạc điện thoại xong vội lên lớp nên để quên cục sạc dự phòng màu đen.",
                "category": "Thiết bị điện tử",
                "location": "Tòa A",
                "secret_details": "Cục sạc hãng Anker mặt dưới có dán tem cửa hàng màu xanh dương",
                "storage_note": None,
                "contact_phone": users["quang"].phone,
                "image": None,
                "report_count": 1,
                "reject_reason": None,
                "hours_ago": 60,
            },
            # --- 2 bài PENDING (chờ Admin duyệt) ---
            {
                "key": "pending_keychain",
                "type": PostType.FOUND,
                "status": PostStatus.PENDING,
                "author": "truong",
                "title": "Nhặt được chìa khóa phòng gắn móc thú bông xanh tại Tòa F",
                "description": "Mình nhặt được chiếc chìa khóa gắn móc thú bông màu xanh dương đặt trên bàn học khu vực Tòa F vào cuối buổi sáng nay.",
                "category": "Chìa khóa",
                "location": "Tòa F",
                "secret_details": "Trên vòng khóa có thêm một chiếc móc chuông đồng nhỏ",
                "storage_note": None,
                "contact_phone": users["truong"].phone,
                "image": "mockhoa.jpg",
                "report_count": 0,
                "reject_reason": None,
                "hours_ago": 1,
            },
            {
                "key": "pending_mouse_lost",
                "type": PostType.LOST,
                "status": PostStatus.PENDING,
                "author": "truong",
                "title": "Thất lạc chuột không dây Logitech màu đen tại phòng máy Tòa B",
                "description": "Mình để quên chuột máy tính không dây kèm đầu thu USB tại khu vực phòng máy thực hành Tòa B chiều nay.",
                "category": "Thiết bị điện tử",
                "location": "Tòa B",
                "secret_details": "Nắp pin chuột có dán mảnh băng keo trong suốt cố định",
                "storage_note": None,
                "contact_phone": users["truong"].phone,
                "image": None,
                "report_count": 0,
                "reject_reason": None,
                "hours_ago": 2,
            },
            # --- 1 bài HANDOVER_PENDING (đơn ACCEPTED của Trần Thanh Trà) ---
            {
                "key": "handover_keychain",
                "type": PostType.FOUND,
                "status": PostStatus.HANDOVER_PENDING,
                "author": "quang",
                "title": "Nhặt được chìa khóa gắn móc thú bông xanh tại bàn học Tòa B",
                "description": "Cuối ca học chiều ở Tòa B mình nhặt được chùm chìa khóa có móc thú bông màu xanh nằm trên mặt bàn dãy thứ hai.",
                "category": "Chìa khóa",
                "location": "Tòa B",
                "secret_details": "Chìa khóa hiệu Solex khắc số 04 ở mặt sau, phần tai thú bông có chỉ may lại",
                "storage_note": None,
                "contact_phone": users["quang"].phone,
                "image": "mockhoa.jpg",
                "report_count": 0,
                "reject_reason": None,
                "hours_ago": 72,
            },
            # --- 3 bài RESOLVED (đã hoàn tất trao trả) ---
            {
                "key": "resolved_casio",
                "type": PostType.FOUND,
                "status": PostStatus.RESOLVED,
                "author": "tra",
                "title": "Nhặt được máy tính Casio fx-580VN X tại khu vực Tòa E",
                "description": "Mình nhặt được máy tính Casio fx-580VN X để quên trên bục giảng tại Tòa E sau giờ học buổi sáng.",
                "category": "Đồ dùng học tập",
                "location": "Tòa E",
                "secret_details": "Phía sau máy tính có nhãn tên lớp CĐTH23",
                "storage_note": None,
                "contact_phone": users["tra"].phone,
                "image": "casio.jpg",
                "report_count": 0,
                "reject_reason": None,
                "hours_ago": 120,
            },
            {
                "key": "resolved_wallet",
                "type": PostType.FOUND,
                "status": PostStatus.RESOLVED,
                "author": "tra",
                "title": "Nhặt được ví da nâu tại bàn ăn Căn tin Nhà B",
                "description": "Buổi trưa mình thấy chiếc ví da màu nâu bị bỏ quên trên bàn gần quầy nước Căn tin Nhà B nên đã giữ giúp và gửi văn phòng.",
                "category": "Ví tiền / Túi xách",
                "location": "Căn tin Nhà B",
                "secret_details": "Bên trong có thẻ sinh viên Khoa Công nghệ Thông tin và một tấm ảnh thẻ 3x4",
                "storage_note": None,
                "contact_phone": users["tra"].phone,
                "image": "vi.jpg",
                "report_count": 0,
                "reject_reason": None,
                "hours_ago": 168,
            },
            {
                "key": "resolved_watch",
                "type": PostType.FOUND,
                "status": PostStatus.RESOLVED,
                "author": "thinh",
                "title": "Nhặt được đồng hồ Casio dây da nâu tại Căn tin Nhà F",
                "description": "Mình nhặt được chiếc đồng hồ đeo tay Casio dây da màu nâu gần khu vực bồn rửa tay Căn tin Nhà F.",
                "category": "Đồ dùng cá nhân",
                "location": "Căn tin Nhà F",
                "secret_details": "Kim giây lệch nhẹ và khóa gài kim loại có vết trầy nhỏ",
                "storage_note": None,
                "contact_phone": users["thinh"].phone,
                "image": "dongho.jpg",
                "report_count": 0,
                "reject_reason": None,
                "hours_ago": 216,
            },
            # --- 1 bài REJECTED của Trần Thanh Trà ---
            {
                "key": "rejected_tra",
                "type": PostType.LOST,
                "status": PostStatus.REJECTED,
                "author": "tra",
                "title": "Thất lạc giáo trình Cơ sở dữ liệu và vở ghi chép",
                "description": "Mình làm rơi cuốn giáo trình cùng vở bài tập trên đường đi học buổi sáng, bạn nào thấy cho mình xin lại.",
                "category": "Đồ dùng học tập",
                "location": "Tòa B",
                "secret_details": "Trang đầu có ghi tên Trần Thanh Trà lớp CĐTH23DĐD",
                "storage_note": None,
                "contact_phone": users["tra"].phone,
                "image": None,
                "report_count": 0,
                "reject_reason": "Thiếu thông tin mô tả địa điểm cụ thể, vui lòng bổ sung và gửi duyệt lại",
                "hours_ago": 96,
            },
        ]

        posts: dict[str, Post] = {}
        for p in posts_data:
            event_time = now - timedelta(hours=p["hours_ago"])
            post = Post(
                user_id=users[p["author"]].id,
                type=p["type"],
                title=p["title"],
                description=p["description"],
                category_id=categories[p["category"]].id,
                location_id=locations[p["location"]].id,
                event_time=event_time,
                storage_note=p["storage_note"],
                contact_phone=p["contact_phone"],
                secret_details=p["secret_details"],
                status=p["status"],
                report_count=p["report_count"],
                reject_reason=p["reject_reason"],
                created_at=event_time,
            )
            db.add(post)
            db.flush()

            if p["image"]:
                img_info = uploaded_images[p["image"]]
                db.add(
                    PostImage(
                        post_id=post.id,
                        url=img_info["url"],
                        public_id=img_info["public_id"],
                        sort_order=0,
                    )
                )

            posts[p["key"]] = post
        db.commit()

        # 5. Đơn nhận đồ (5 đơn: 1 PENDING, 1 ACCEPTED cho Trà, 3 COMPLETED khớp 3 bài RESOLVED)
        accepted_code = "582941"
        claims_data = [
            ClaimRequest(
                post_id=posts["found_smartkey"].id,
                claimant_id=users["truong"].id,
                description="Chìa khóa Smartkey Honda của xe Vision mình bị rơi sáng nay ở Tòa A, đi kèm thẻ từ màu xanh nhạt và chìa khóa cơ Việt Tiệp.",
                evidence_images=[],
                handover_code=None,
                status=ClaimStatus.PENDING,
                created_at=now - timedelta(hours=1),
            ),
            ClaimRequest(
                post_id=posts["handover_keychain"].id,
                claimant_id=users["tra"].id,
                description="Chùm chìa khóa gắn móc thú bông xanh đó là của mình bỏ quên ở Tòa B; chìa khóa hiệu Solex mặt sau có khắc số 04 và phần tai thú bông từng bị bung chỉ được mình khâu lại.",
                evidence_images=[],
                handover_code=accepted_code,
                status=ClaimStatus.ACCEPTED,
                admin_note="Minh chứng khớp với đặc điểm bí mật người nhặt cung cấp. Đã duyệt hẹn nhận đồ tại Phòng CTCT-HSSV.",
                resolved_by=users["admin"].id,
                resolved_at=now - timedelta(hours=12),
                created_at=now - timedelta(hours=20),
            ),
            ClaimRequest(
                post_id=posts["resolved_casio"].id,
                claimant_id=users["truong"].id,
                description="Máy tính Casio fx-580VN X của mình để quên ở khu vực Tòa E, mặt sau nắp trượt có dán nhãn tên lớp CĐTH23.",
                evidence_images=[],
                handover_code="319406",
                status=ClaimStatus.COMPLETED,
                admin_note="Đã đối chiếu đúng thẻ sinh viên và mã nhận đồ tại quầy.",
                resolved_by=users["admin"].id,
                resolved_at=now - timedelta(hours=90),
                created_at=now - timedelta(hours=105),
            ),
            ClaimRequest(
                post_id=posts["resolved_wallet"].id,
                claimant_id=users["truong"].id,
                description="Ví da màu nâu bị bỏ quên ở Căn tin Nhà B, bên trong có thẻ sinh viên Khoa Công nghệ Thông tin mang tên Nguyễn Đình Trường và tấm ảnh thẻ 3x4.",
                evidence_images=[],
                handover_code="740285",
                status=ClaimStatus.COMPLETED,
                admin_note="Sinh viên đã nhận lại đầy đủ giấy tờ tại Phòng CTCT-HSSV.",
                resolved_by=users["admin"].id,
                resolved_at=now - timedelta(hours=140),
                created_at=now - timedelta(hours=155),
            ),
            ClaimRequest(
                post_id=posts["resolved_watch"].id,
                claimant_id=users["quang"].id,
                description="Đồng hồ Casio mặt vuông dây da nâu của mình bị rơi gần khu vực bồn rửa tay Căn tin Nhà F, kim giây lệch nhẹ và khóa gài có vết trầy nhỏ.",
                evidence_images=[],
                handover_code="628491",
                status=ClaimStatus.COMPLETED,
                admin_note="Đã xác nhận đúng mã nhận đồ và trao trả tài sản tại Phòng CTCT-HSSV.",
                resolved_by=users["admin"].id,
                resolved_at=now - timedelta(hours=190),
                created_at=now - timedelta(hours=205),
            ),
        ]
        db.add_all(claims_data)
        db.commit()

        # 6. Bình luận (3 bình luận tự nhiên)
        comments_data = [
            PostComment(
                post_id=posts["lost_locknlock"].id,
                user_id=users["quang"].id,
                content="Chiều qua mình thấy cô lao công có nhặt một bình màu xanh ở khu vực Tòa B đem xuống Phòng CTCT-HSSV, bạn xuống hỏi thử xem nhé.",
                created_at=now - timedelta(hours=4),
            ),
            PostComment(
                post_id=posts["found_smartkey"].id,
                user_id=users["tra"].id,
                content="Mình chia sẻ giúp lên nhóm lớp để bạn nào mất thấy sớm nhé, cảm ơn bạn đã gửi Phòng CTCT-HSSV.",
                created_at=now - timedelta(hours=2),
            ),
            PostComment(
                post_id=posts["found_balo"].id,
                user_id=users["truong"].id,
                content="Hình như lúc sáng có bạn đứng tìm balo ngoài hành lang Tòa B, để mình nhắn lên nhóm lớp cho bạn ấy vào xem bài.",
                created_at=now - timedelta(hours=8),
            ),
        ]
        db.add_all(comments_data)
        db.commit()

        # 7. Tin đã lưu cho Trần Thanh Trà (2 bài)
        bookmarks_data = [
            PostBookmark(user_id=users["tra"].id, post_id=posts["found_smartkey"].id),
            PostBookmark(user_id=users["tra"].id, post_id=posts["found_balo"].id),
        ]
        db.add_all(bookmarks_data)
        db.commit()

        # 8. Báo cáo vi phạm OPEN (2 báo cáo khớp report_count=1 ở bài #9 và #10)
        reports_data = [
            PostReport(
                post_id=posts["found_casio"].id,
                user_id=users["thinh"].id,
                reason=ReportReason.OTHER,
                detail="Hình ảnh minh họa chưa rõ góc chụp, nhờ quản trị viên kiểm tra bổ sung thông tin giúp.",
                status=ReportStatus.OPEN,
                created_at=now - timedelta(hours=5),
            ),
            PostReport(
                post_id=posts["lost_powerbank"].id,
                user_id=users["truong"].id,
                reason=ReportReason.SPAM,
                detail="Nội dung mô tả trùng lặp với tin đã đăng trước đó trong ngày.",
                status=ReportStatus.OPEN,
                created_at=now - timedelta(hours=6),
            ),
        ]
        db.add_all(reports_data)
        db.commit()

        # 9. Thông báo cho Trần Thanh Trà (4 thông báo: 2 chưa đọc, 2 đã đọc)
        notifications_data = [
            Notification(
                user_id=users["tra"].id,
                type="claim_accepted",
                title="Đơn nhận đồ đã được chấp thuận!",
                body=f"Minh chứng bài '{posts['handover_keychain'].title}' của bạn đã trùng khớp! Mã nhận đồ tại quầy của bạn là: {accepted_code}. Vui lòng mang thẻ sinh viên đến Phòng CTCT-HSSV để nhận lại tài sản.",
                data={"post_id": posts["handover_keychain"].id, "handover_code": accepted_code},
                is_read=False,
                created_at=now - timedelta(hours=12),
            ),
            Notification(
                user_id=users["tra"].id,
                type="post_rejected",
                title="Bài đăng cần bổ sung thông tin",
                body=f"Bài viết '{posts['rejected_tra'].title}' tạm thời chưa được duyệt. Lý do: Thiếu thông tin mô tả địa điểm cụ thể, vui lòng bổ sung và gửi duyệt lại.",
                data={"post_id": posts["rejected_tra"].id},
                is_read=False,
                created_at=now - timedelta(hours=36),
            ),
            Notification(
                user_id=users["tra"].id,
                type="comment_added",
                title="Có bình luận mới trên bài viết của bạn",
                body=f"Dương Kỳ Quang đã bình luận vào bài '{posts['lost_locknlock'].title}'.",
                data={"post_id": posts["lost_locknlock"].id},
                is_read=True,
                created_at=now - timedelta(hours=4),
            ),
            Notification(
                user_id=users["tra"].id,
                type="handover_completed",
                title="Đồ vật bạn nhặt được đã trao trả thành công!",
                body=f"Món đồ trong bài '{posts['resolved_casio'].title}' đã được bàn giao cho chủ sở hữu. Bạn được cộng +10 điểm uy tín!",
                data={"post_id": posts["resolved_casio"].id},
                is_read=True,
                created_at=now - timedelta(hours=90),
            ),
        ]
        db.add_all(notifications_data)
        db.commit()
        print(f"[SEED] Hoàn tất! ({len(users)} tài khoản, {len(posts)} bài đăng)")

    except Exception as e:
        db.rollback()
        print(f"[SEED ERROR] Lỗi khi seed dữ liệu: {e}")
        raise
    finally:
        db.close()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Khởi tạo dữ liệu mẫu hệ thống Đồ thất lạc Cao Thắng")
    parser.add_argument(
        "--reset",
        action="store_true",
        help="Xóa toàn bộ dữ liệu cũ trước khi nạp lại dữ liệu mẫu",
    )
    args = parser.parse_args()
    seed_database(reset=args.reset)
