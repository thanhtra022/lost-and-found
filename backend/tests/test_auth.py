from datetime import UTC, datetime, timedelta
from unittest.mock import Mock

import pytest
from fastapi.testclient import TestClient

from app.core.config import settings
from app.main import app
from app.models.user import User, UserRole
from app.schemas.auth import UserLoginRequest, UserRegisterRequest
from app.services.auth_service import AuthService

client = TestClient(app)


def test_register_does_not_send_email_otp(monkeypatch):
    db = Mock()
    db.scalar.return_value = None

    def refresh_user(user):
        user.id = 1
        user.created_at = datetime.now(UTC)
        user.updated_at = user.created_at

    db.refresh.side_effect = refresh_user
    send_otp = Mock()
    monkeypatch.setattr("app.services.auth_service.EmailService.create_and_send_otp", send_otp)

    user = AuthService.register(
        db,
        UserRegisterRequest(
            email="newstudent@caothang.edu.vn",
            password="Password123!",
            full_name="New Student",
        ),
    )

    assert user.is_verified is True
    send_otp.assert_not_called()


def test_login_requires_verified_email(monkeypatch):
    now = datetime.now(UTC)
    user = User(
        id=1,
        email="student@caothang.edu.vn",
        password_hash="hashed-password",
        full_name="Test Student",
        role=UserRole.STUDENT,
        is_verified=False,
        is_active=True,
        created_at=now,
        updated_at=now,
    )
    db = Mock()
    db.scalar.return_value = user
    monkeypatch.setattr("app.services.auth_service.verify_password", lambda password, hashed: True)

    with pytest.raises(Exception) as excinfo:
        AuthService.login(
            db,
            UserLoginRequest(email="student@caothang.edu.vn", password="Password123!"),
        )
    assert "EMAIL_NOT_VERIFIED" in str(excinfo.value) or "chưa được xác thực" in str(excinfo.value)


def test_register_invalid_email_domain():
    response = client.post(
        "/api/v1/auth/register",
        json={
            "email": "student@gmail.com",
            "password": "Password123!",
            "full_name": "Test Student",
        },
    )
    assert response.status_code == 422
    data = response.json()
    assert data["error"]["code"] == "VALIDATION_ERROR"


def test_register_weak_password():
    response = client.post(
        "/api/v1/auth/register",
        json={
            "email": "weakpwd@caothang.edu.vn",
            "password": "short",
            "full_name": "Test Student",
        },
    )
    assert response.status_code == 422


def test_admin_login():
    response = client.post(
        "/api/v1/auth/login",
        json={
            "email": settings.ADMIN_EMAIL,
            "password": settings.ADMIN_PASSWORD,
        },
    )
    assert response.status_code == 200
    data = response.json()
    assert "access_token" in data
    assert "refresh_token" in data
    assert data["user"]["email"] == settings.ADMIN_EMAIL
    assert data["user"]["role"] == "admin"


def test_get_current_user_me():
    login_res = client.post(
        "/api/v1/auth/login",
        json={
            "email": settings.ADMIN_EMAIL,
            "password": settings.ADMIN_PASSWORD,
        },
    )
    token = login_res.json()["access_token"]

    res = client.get("/api/v1/users/me", headers={"Authorization": f"Bearer {token}"})
    assert res.status_code == 200
    user_data = res.json()
    assert user_data["email"] == settings.ADMIN_EMAIL


def test_refresh_token_flow():
    login_res = client.post(
        "/api/v1/auth/login",
        json={
            "email": settings.ADMIN_EMAIL,
            "password": settings.ADMIN_PASSWORD,
        },
    )
    refresh_token = login_res.json()["refresh_token"]

    refresh_res = client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": refresh_token},
    )
    assert refresh_res.status_code == 200
    new_tokens = refresh_res.json()
    assert "access_token" in new_tokens
    assert "refresh_token" in new_tokens

    reuse_res = client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": refresh_token},
    )
    assert reuse_res.status_code == 401
    assert reuse_res.json()["error"]["code"] == "TOKEN_REUSED"


def test_register_duplicate_user_code():
    from app.core.errors import ConflictException

    db = Mock()
    # Mock finding an existing user with the same user_code
    db.scalar.side_effect = [None, Mock()]

    with pytest.raises(ConflictException) as excinfo:
        AuthService.register(
            db,
            UserRegisterRequest(
                email="student2@caothang.edu.vn",
                password="Password123!",
                full_name="Duplicate Code Student",
                user_code="0306211001",
            ),
        )

    assert excinfo.value.code == "USER_CODE_EXISTS"
    assert "Mã sinh viên/cán bộ đã tồn tại" in excinfo.value.message

def test_login_locks_after_five_failed_attempts(monkeypatch):
    now = datetime.now(UTC)
    user = User(
        id=1,
        email="student@caothang.edu.vn",
        password_hash="hashed-password",
        full_name="Test Student",
        role=UserRole.STUDENT,
        is_verified=True,
        is_active=True,
        failed_login_attempts=4,
        lockout_until=None,
        created_at=now,
        updated_at=now,
    )

    db = Mock()
    db.scalar.return_value = user
    monkeypatch.setattr(
        "app.services.auth_service.verify_password",
        lambda password, hashed: False,
    )

    with pytest.raises(Exception) as excinfo:
        AuthService.login(
            db,
            UserLoginRequest(
                email="student@caothang.edu.vn",
                password="PasswordSai123",
            ),
        )

    assert getattr(excinfo.value, "code", "") == "LOGIN_LOCKED"
    assert user.lockout_until is not None