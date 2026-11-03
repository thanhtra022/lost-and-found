from datetime import UTC, datetime
from unittest.mock import Mock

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


def test_login_allows_unverified_email(monkeypatch):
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
    monkeypatch.setattr("app.services.auth_service.create_access_token", lambda **kwargs: "access-token")
    monkeypatch.setattr(
        "app.services.auth_service.create_refresh_token",
        lambda **kwargs: ("refresh-token", "token-id", now),
    )

    tokens = AuthService.login(
        db,
        UserLoginRequest(email="student@caothang.edu.vn", password="Password123!"),
    )

    assert tokens.user.is_verified is False
    assert tokens.access_token == "access-token"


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
