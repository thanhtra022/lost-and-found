import hashlib
import logging
import secrets
from datetime import UTC, datetime, timedelta

from sqlalchemy import desc, select
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.errors import BadRequestException
from app.models.email_otp import EmailOtp, OtpPurpose
from app.models.user import User

logger = logging.getLogger("email_service")


def generate_otp_code() -> str:
    return f"{secrets.randbelow(1_000_000):06d}"  


def hash_otp_code(code: str) -> str:
    return hashlib.sha256(code.encode("utf-8")).hexdigest()


class EmailService:
    @staticmethod
    def create_and_send_otp(db: Session, user: User, purpose: OtpPurpose) -> str:
        latest_otp_stmt = (
            select(EmailOtp)
            .where(EmailOtp.user_id == user.id, EmailOtp.purpose == purpose)
            .order_by(desc(EmailOtp.created_at))
            .limit(1)
        )
        latest_otp = db.scalar(latest_otp_stmt)

        now = datetime.now(UTC)
        if latest_otp:
            created_at = latest_otp.created_at
            if created_at.tzinfo is None:
                created_at = created_at.replace(tzinfo=UTC)
            diff = (now - created_at).total_seconds()
            if 0 <= diff < 60:
                wait_sec = max(1, int(60 - diff))
                raise BadRequestException(
                    code="OTP_RATE_LIMIT",
                    message=f"Vui lòng chờ {wait_sec} giây trước khi yêu cầu mã OTP mới",
                )

        code = generate_otp_code()
        code_hash = hash_otp_code(code)
        expires_at = now + timedelta(minutes=settings.OTP_EXPIRE_MINUTES)

        otp_record = EmailOtp(
            user_id=user.id,
            purpose=purpose,
            code_hash=code_hash,
            expires_at=expires_at,
            created_at=now,
            attempts=0,
        )
        db.add(otp_record)
        db.commit()
        if settings.ENV == "dev":
            # Luôn in OTP ra terminal để tiện debug trong quá trình phát triển
            print("\n========================================================")
            print(f"[EMAIL OTP] Gửi tới: {user.email}")
            print(f"[EMAIL OTP] Mục đích: {purpose.value}")
            print(f"[EMAIL OTP] MÃ OTP: {code} (Hết hạn sau {settings.OTP_EXPIRE_MINUTES} phút)")
            print("========================================================\n")
            logger.info("OTP sent to %s for %s: %s", user.email, purpose.value, code)
        else:
            logger.info("OTP sent to %s for %s", user.email, purpose.value)

        if settings.SMTP_HOST and settings.SMTP_USER and settings.SMTP_PASSWORD:
            try:
                import smtplib
                from email.mime.text import MIMEText

                subject = "Mã xác thực - Quản lý Đồ thất lạc Cao Thắng"
                body = f"Chào {user.full_name},\n\nMã OTP xác thực của bạn là: {code}\nMã có hiệu lực trong {settings.OTP_EXPIRE_MINUTES} phút.\n\nNếu bạn không thực hiện yêu cầu này, vui lòng bỏ qua email."
                from email.header import Header
                from email.utils import formataddr

                msg = MIMEText(body, "plain", "utf-8")
                msg["Subject"] = Header(subject, "utf-8")
                sender_name = str(Header("Đồ Thất Lạc Cao Thắng", "utf-8"))
                msg["From"] = formataddr((sender_name, settings.SMTP_USER))
                msg["To"] = user.email

                if settings.SMTP_PORT == 465:
                    with smtplib.SMTP_SSL(settings.SMTP_HOST, settings.SMTP_PORT, timeout=10) as server:
                        server.login(settings.SMTP_USER, settings.SMTP_PASSWORD)
                        server.send_message(msg)
                else:
                    with smtplib.SMTP(settings.SMTP_HOST, settings.SMTP_PORT, timeout=10) as server:
                        server.starttls()
                        server.login(settings.SMTP_USER, settings.SMTP_PASSWORD)
                        server.send_message(msg)
                logger.info("Gửi email SMTP thành công tới: %s", user.email)
            except Exception as e:
                logger.error("Lỗi khi gửi email SMTP: %s", str(e))
                if settings.ENV != "dev":
                    raise BadRequestException(code="EMAIL_SEND_FAILED", message="Không thể gửi email OTP") from e

        return code

    @staticmethod
    def verify_otp(db: Session, user: User, purpose: OtpPurpose, code: str) -> bool:
        stmt = (
            select(EmailOtp)
            .where(
                EmailOtp.user_id == user.id,
                EmailOtp.purpose == purpose,
                EmailOtp.used_at.is_(None),
            )
            .order_by(desc(EmailOtp.created_at))
            .limit(1)
        )
        otp_record = db.scalar(stmt)

        if not otp_record:
            raise BadRequestException(code="INVALID_OTP", message="Mã OTP không hợp lệ hoặc đã được sử dụng")

        now = datetime.now(UTC)
        expires_at = otp_record.expires_at
        if expires_at.tzinfo is None:
            expires_at = expires_at.replace(tzinfo=UTC)

        if now > expires_at:
            raise BadRequestException(code="OTP_EXPIRED", message="Mã OTP đã hết hạn")

        if otp_record.attempts >= 5:
            raise BadRequestException(
                code="OTP_MAX_ATTEMPTS",
                message="Bạn đã nhập sai mã OTP quá 5 lần. Vui lòng yêu cầu mã mới",
            )

        if otp_record.code_hash != hash_otp_code(code.strip()):
            otp_record.attempts += 1
            db.commit()
            remaining = 5 - otp_record.attempts
            raise BadRequestException(
                code="INVALID_OTP",
                message=f"Mã OTP không chính xác. Bạn còn {remaining} lần thử",
            )

        otp_record.used_at = now
        db.commit()
        return True
