import io
from unittest.mock import patch

from fastapi.testclient import TestClient

from app.core.config import settings
from app.main import app

client = TestClient(app)


def test_upload_image_unauthorized():
    response = client.post(
        "/api/v1/upload/image",
        files={"file": ("test.jpg", b"fake-bytes", "image/jpeg")},
    )
    assert response.status_code == 401


def test_upload_image_invalid_type():
    login_res = client.post(
        "/api/v1/auth/login",
        json={"email": settings.ADMIN_EMAIL, "password": settings.ADMIN_PASSWORD},
    )
    token = login_res.json()["access_token"]

    response = client.post(
        "/api/v1/upload/image",
        headers={"Authorization": f"Bearer {token}"},
        files={"file": ("test.txt", b"plain text", "text/plain")},
    )
    assert response.status_code == 400
    assert response.json()["error"]["code"] == "INVALID_IMAGE_TYPE"


def test_upload_image_success():
    login_res = client.post(
        "/api/v1/auth/login",
        json={"email": settings.ADMIN_EMAIL, "password": settings.ADMIN_PASSWORD},
    )
    token = login_res.json()["access_token"]

    fake_image = io.BytesIO(b"fake-image-bytes-for-test")
    with patch("cloudinary.uploader.upload") as mock_upload:
        mock_upload.return_value = {
            "secure_url": "https://res.cloudinary.com/dyqf0yvma/image/upload/v1/lostfound/test123.webp",
            "public_id": "lostfound/test123",
        }
        response = client.post(
            "/api/v1/upload/image",
            headers={"Authorization": f"Bearer {token}"},
            files={"file": ("sample.png", fake_image, "image/png")},
        )
    assert response.status_code == 200
    data = response.json()
    assert "secure_url" in data
    assert "public_id" in data
    assert data["public_id"].startswith("lostfound/")


def test_delete_image_as_admin():
    login_res = client.post(
        "/api/v1/auth/login",
        json={"email": settings.ADMIN_EMAIL, "password": settings.ADMIN_PASSWORD},
    )
    token = login_res.json()["access_token"]

    response = client.delete(
        "/api/v1/upload/image/lostfound/sample_delete_123",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert response.status_code == 200
    assert response.json()["message"] == "Đã xóa ảnh thành công"
