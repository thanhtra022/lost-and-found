from datetime import timedelta

import pytest

from app.core.errors import UnauthorizedException
from app.core.security import (
    create_access_token,
    create_refresh_token,
    decode_token,
    get_password_hash,
    verify_password,
)


def test_password_hashing():
    raw_password = "SecurePassword123"
    hashed = get_password_hash(raw_password)
    assert hashed != raw_password
    assert verify_password(raw_password, hashed) is True
    assert verify_password("WrongPassword123", hashed) is False


def test_access_token_claims():
    user_id = 42
    role = "student"
    token = create_access_token(user_id=user_id, role=role)
    payload = decode_token(token)

    assert payload["sub"] == str(user_id)
    assert payload["role"] == role
    assert payload["type"] == "access"
    assert "jti" in payload
    assert "exp" in payload


def test_refresh_token_generation():
    user_id = 99
    role = "admin"
    token, jti, expire = create_refresh_token(user_id=user_id, role=role)
    payload = decode_token(token)

    assert payload["sub"] == str(user_id)
    assert payload["role"] == role
    assert payload["type"] == "refresh"
    assert payload["jti"] == jti
    assert "exp" in payload


def test_invalid_token():
    with pytest.raises(UnauthorizedException):
        decode_token("invalid.token.here")


def test_expired_token():
    token = create_access_token(user_id=1, role="student", expires_delta=timedelta(seconds=-10))
    with pytest.raises(UnauthorizedException):
        decode_token(token)
