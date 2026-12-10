from datetime import UTC, datetime, timedelta

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.errors import (
    BadRequestException,
    ConflictException,
    ForbiddenException,
    NotFoundException,
    UnauthorizedException,
    RateLimitException,
)
from app.core.security import (
    create_access_token,
    create_refresh_token,
    create_reset_token,
    decode_token,
    get_password_hash,
    verify_password,
)
from app.models.email_otp import OtpPurpose
from app.models.refresh_token import RefreshToken
from app.models.user import User, UserRole
from app.schemas.auth import (
    RefreshTokenRequest,
    ResetPasswordRequest,
    ResetTokenResponse,
    TokenResponse,
    UserLoginRequest,
    UserRegisterRequest,
    UserResponse,
    VerifyEmailRequest,
    VerifyResetCodeRequest,
)
from app.services.email_service import EmailService


class AuthService:
    @staticmethod
    def register(db: Session, req: UserRegisterRequest) -> UserResponse:
        stmt = select(User).where(User.email == req.email)
        if db.scalar(stmt):
            raise ConflictException(code="EMAIL_EXISTS", message="Email này đã được sử dụng")

        if req.user_code:
            code_stmt = select(User).where(User.user_code == req.user_code.strip())
            if db.scalar(code_stmt):
                raise ConflictException(code="USER_CODE_EXISTS", message="Mã sinh viên/cán bộ đã tồn tại")

        user = User(
            email=req.email,
            password_hash=get_password_hash(req.password),
            full_name=req.full_name,
            phone=req.phone,
            user_code=req.user_code.strip() if req.user_code else None,
            department=req.department,
            role=UserRole.STUDENT,
            reputation_score=0,
            is_verified=True,
            is_active=True,
        )
        db.add(user)
        db.commit()
        db.refresh(user)

        return UserResponse.model_validate(user)

    @staticmethod
    def verify_email(db: Session, req: VerifyEmailRequest) -> UserResponse:
        user = db.scalar(select(User).where(User.email == req.email))
        if not user:
            raise NotFoundException(code="USER_NOT_FOUND", message="Người dùng không tồn tại")

        if user.is_verified:
            return UserResponse.model_validate(user)

        EmailService.verify_otp(db, user, OtpPurpose.VERIFY_EMAIL, req.code)

        user.is_verified = True
        db.commit()
        db.refresh(user)

        return UserResponse.model_validate(user)

    @staticmethod
    def resend_verification(db: Session, email: str) -> None:
        user = db.scalar(select(User).where(User.email == email))
        if not user:
            raise NotFoundException(
                code="USER_NOT_FOUND",
                message="Người dùng không tồn tại",
            )

        if user.is_verified:
            raise BadRequestException(
                code="ALREADY_VERIFIED",
                message="Tài khoản này đã được xác thực",
            )

        EmailService.create_and_send_otp(
            db,
            user,
            OtpPurpose.VERIFY_EMAIL,
        )

    @staticmethod
    def login(
        db: Session,
        req: UserLoginRequest,
        device_info: str | None = None,
    ) -> TokenResponse:
        max_failed_attempts = 5
        lockout_duration = timedelta(minutes=5)

        user = db.scalar(select(User).where(User.email == req.email))
        if not user:
            raise UnauthorizedException(
                code="INVALID_CREDENTIALS",
                message="Email hoặc mật khẩu không chính xác",
            )

        now = datetime.now(UTC)

        if user.lockout_until:
            lockout_until = user.lockout_until

            if lockout_until.tzinfo is None:
                lockout_until = lockout_until.replace(tzinfo=UTC)

            if now < lockout_until:
                retry_after_seconds = max(
                    1,
                    int((lockout_until - now).total_seconds()),
                )

                raise RateLimitException(
                    code="LOGIN_LOCKED",
                    message="Tài khoản tạm khóa do nhập sai quá 5 lần",
                    details=[
                        {
                            "retry_after_seconds": retry_after_seconds,
                        }
                    ],
                )

            user.failed_login_attempts = 0
            user.lockout_until = None
            db.commit()

        if not verify_password(req.password, user.password_hash):
            user.failed_login_attempts = (
                (user.failed_login_attempts or 0) + 1
            )

            if user.failed_login_attempts >= max_failed_attempts:
                user.failed_login_attempts = 0
                user.lockout_until = (
                    datetime.now(UTC) + lockout_duration
                )
                db.commit()

                raise RateLimitException(
                    code="LOGIN_LOCKED",
                    message="Bạn đã nhập sai mật khẩu quá 5 lần. Vui lòng thử lại sau 5 phút",
                    details=[
                        {
                            "retry_after_seconds": 300,
                        }
                    ],
                )

            remaining_attempts = (
                max_failed_attempts - user.failed_login_attempts
            )
            db.commit()

            raise UnauthorizedException(
                code="INVALID_CREDENTIALS",
                message=(
                    "Email hoặc mật khẩu không chính xác. "
                    f"Bạn còn {remaining_attempts} lần thử"
                ),
            )

        user.failed_login_attempts = 0
        user.lockout_until = None
        db.commit()

        if not user.is_active:
            raise ForbiddenException(
                code="ACCOUNT_DISABLED",
                message="Tài khoản đã bị vô hiệu hóa",
            )

        if not user.is_verified:
            raise ForbiddenException(
                code="EMAIL_NOT_VERIFIED",
                message="Tài khoản chưa được xác thực email.",
            )

        access_token = create_access_token(
            user_id=user.id,
            role=user.role.value,
        )
        refresh_token, jti, expires_at = create_refresh_token(
            user_id=user.id,
            role=user.role.value,
        )

        refresh_record = RefreshToken(
            user_id=user.id,
            jti=jti,
            expires_at=expires_at,
            device_info=device_info,
        )
        db.add(refresh_record)
        db.commit()

        return TokenResponse(
            access_token=access_token,
            refresh_token=refresh_token,
            token_type="bearer",
            user=UserResponse.model_validate(user),
        )

    @staticmethod
    def refresh(db: Session, req: RefreshTokenRequest, device_info: str | None = None) -> TokenResponse:
        payload = decode_token(req.refresh_token)
        if payload.get("type") != "refresh":
            raise UnauthorizedException(code="INVALID_TOKEN", message="Loại token không hợp lệ")

        jti = payload.get("jti")
        user_id_str = payload.get("sub")
        if not jti or not user_id_str:
            raise UnauthorizedException(code="INVALID_TOKEN", message="Token không hợp lệ")

        user_id = int(user_id_str)
        user = db.scalar(select(User).where(User.id == user_id))
        if not user or not user.is_active:
            raise ForbiddenException(code="ACCOUNT_DISABLED", message="Tài khoản đã bị vô hiệu hóa hoặc không tồn tại")

        token_record = db.scalar(select(RefreshToken).where(RefreshToken.jti == jti))

        if not token_record or token_record.revoked_at is not None:
            now = datetime.now(UTC)
            active_tokens = db.scalars(
                select(RefreshToken).where(RefreshToken.user_id == user_id, RefreshToken.revoked_at.is_(None))
            ).all()
            for t in active_tokens:
                t.revoked_at = now
            db.commit()
            raise UnauthorizedException(
                code="TOKEN_REUSED",
                message="Phát hiện token đã sử dụng lại. Toàn bộ phiên đăng nhập đã bị hủy",
            )

        now = datetime.now(UTC)
        token_record.revoked_at = now

        new_access = create_access_token(user_id=user.id, role=user.role.value)
        new_refresh, new_jti, new_expires = create_refresh_token(user_id=user.id, role=user.role.value)

        new_record = RefreshToken(
            user_id=user.id,
            jti=new_jti,
            expires_at=new_expires,
            device_info=device_info,
        )
        db.add(new_record)
        db.commit()

        return TokenResponse(
            access_token=new_access,
            refresh_token=new_refresh,
            token_type="bearer",
            user=UserResponse.model_validate(user),
        )

    @staticmethod
    def logout(db: Session, req: RefreshTokenRequest, current_user: User) -> None:
        try:
            payload = decode_token(req.refresh_token)
            jti = payload.get("jti")
            if jti:
                token_record = db.scalar(
                    select(RefreshToken).where(
                        RefreshToken.jti == jti, RefreshToken.user_id == current_user.id
                    )
                )
                if token_record and token_record.revoked_at is None:
                    token_record.revoked_at = datetime.now(UTC)
                    db.commit()
        except Exception:
            pass

    @staticmethod
    def logout_all(db: Session, user: User) -> None:
        now = datetime.now(UTC)
        active_tokens = db.scalars(
            select(RefreshToken).where(RefreshToken.user_id == user.id, RefreshToken.revoked_at.is_(None))
        ).all()
        for t in active_tokens:
            t.revoked_at = now
        db.commit()

    @staticmethod
    def forgot_password(db: Session, email: str) -> None:
        user = db.scalar(select(User).where(User.email == email))
        if user and user.is_active:
            print(f"[AUTH] Quên mật khẩu cho email hợp lệ: {email} -> Đang tạo và gửi OTP...")
            try:
                EmailService.create_and_send_otp(db, user, OtpPurpose.RESET_PASSWORD)
            except BadRequestException:
                raise
            except Exception as e:
                print(f"[AUTH ERROR] Gửi OTP thất bại: {e}")
        else:
            print(f"[AUTH] Quên mật khẩu: Email '{email}' KHÔNG TỒN TẠI trong hệ thống hoặc bị khóa -> Bỏ qua không gửi OTP.")

    @staticmethod
    def verify_reset_code(db: Session, req: VerifyResetCodeRequest) -> ResetTokenResponse:
        user = db.scalar(select(User).where(User.email == req.email))
        if not user or not user.is_active:
            raise NotFoundException(code="USER_NOT_FOUND", message="Người dùng không tồn tại hoặc đã bị khóa")

        EmailService.verify_otp(db, user, OtpPurpose.RESET_PASSWORD, req.code)
        user.is_verified = True
        db.commit()

        reset_token = create_reset_token(email=user.email)
        return ResetTokenResponse(reset_token=reset_token)

    @staticmethod
    def reset_password(db: Session, req: ResetPasswordRequest) -> None:
        payload = decode_token(req.reset_token)
        if payload.get("type") != "reset":
            raise UnauthorizedException(code="INVALID_TOKEN", message="Token đặt lại mật khẩu không hợp lệ")

        email = payload.get("sub")
        if not email:
            raise UnauthorizedException(code="INVALID_TOKEN", message="Token không hợp lệ")

        user = db.scalar(select(User).where(User.email == email))
        if not user or not user.is_active:
            raise NotFoundException(code="USER_NOT_FOUND", message="Người dùng không tồn tại")

        user.password_hash = get_password_hash(req.new_password)
        user.is_verified = True
        user.failed_login_attempts = 0
        user.lockout_until = None

        now = datetime.now(UTC)
        active_tokens = db.scalars(
            select(RefreshToken).where(RefreshToken.user_id == user.id, RefreshToken.revoked_at.is_(None))
        ).all()
        for t in active_tokens:
            t.revoked_at = now

        db.commit()
