from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_get_categories():
    response = client.get("/api/v1/categories")
    assert response.status_code == 200
    categories = response.json()
    assert len(categories) == 9
    names = [c["name"] for c in categories]
    assert "Ví" in names
    assert "Điện thoại" in names


def test_get_locations():
    response = client.get("/api/v1/locations")
    assert response.status_code == 200
    locations = response.json()
    assert len(locations) == 10
    names = [loc["name"] for loc in locations]
    assert "Tòa A" in names
    assert "Thư viện" in names


def test_get_posts_pagination_and_filter():
    response = client.get("/api/v1/posts?page=1&limit=10")
    assert response.status_code == 200
    data = response.json()
    assert "items" in data
    assert len(data["items"]) == 10
    assert data["total"] >= 20
    assert data["page"] == 1
    assert data["limit"] == 10

    lost_res = client.get("/api/v1/posts?type=lost")
    assert lost_res.status_code == 200
    for p in lost_res.json()["items"]:
        assert p["type"] == "lost"

    found_res = client.get("/api/v1/posts?type=found")
    assert found_res.status_code == 200
    for p in found_res.json()["items"]:
        assert p["type"] == "found"


def test_get_post_detail_anonymously_hides_secret():
    res = client.get("/api/v1/posts?limit=1")
    post_id = res.json()["items"][0]["id"]

    detail_res = client.get(f"/api/v1/posts/{post_id}")
    assert detail_res.status_code == 200
    detail = detail_res.json()
    assert detail["id"] == post_id
    assert "category" in detail
    assert "location" in detail
    assert "author" in detail
    assert detail["secret_details"] is None
    assert detail["is_owner"] is False
def test_search_posts_by_keyword():
    response = client.get(
        "/api/v1/posts/search",
        params={"q": "nâu da bò", "page": 1, "limit": 10},
    )

    assert response.status_code == 200
    data = response.json()
    assert "items" in data
    assert data["page"] == 1
    assert data["limit"] == 10
    assert data["total"] > 0
    assert data["total"] == 1
    assert "nâu da bò" in data["items"][0]["title"].lower()