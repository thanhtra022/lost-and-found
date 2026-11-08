from datetime import UTC, datetime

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


def test_toggle_bookmark_service():
    from unittest.mock import Mock

    from app.models.post import Post, PostStatus
    from app.models.post_bookmark import PostBookmark
    from app.models.user import User
    from app.services.post_service import PostService

    db = Mock()
    user = User(id=1, email="test@caothang.edu.vn")
    post = Post(id=5, user_id=2, status=PostStatus.APPROVED)

    # First toggle: not bookmarked yet -> creates bookmark
    db.scalar.side_effect = [post, None]
    bookmarked = PostService.toggle_bookmark(db=db, post_id=5, current_user=user)
    assert bookmarked is True
    assert db.add.called

    # Second toggle: already bookmarked -> deletes bookmark
    existing_bookmark = PostBookmark(id=1, user_id=1, post_id=5)
    db.scalar.side_effect = [post, existing_bookmark]
    bookmarked_again = PostService.toggle_bookmark(db=db, post_id=5, current_user=user)
    assert bookmarked_again is False
    assert db.delete.called


def test_update_post_service_unit():
    from datetime import datetime
    from unittest.mock import Mock

    import pytest

    from app.core.errors import ConflictException, ForbiddenException
    from app.models.category import Category
    from app.models.location import Location
    from app.models.post import Post, PostStatus, PostType
    from app.models.user import User, UserRole
    from app.schemas.post import UpdatePostRequest
    from app.services.post_service import PostService

    db = Mock()
    now = datetime.now(UTC)
    owner = User(
        id=10,
        email="owner@caothang.edu.vn",
        full_name="Nguyễn Văn A",
        role=UserRole.STUDENT,
        created_at=now,
        updated_at=now,
    )
    other = User(
        id=99,
        email="other@caothang.edu.vn",
        full_name="Trần Văn B",
        role=UserRole.STUDENT,
        created_at=now,
        updated_at=now,
    )
    cat = Category(id=1, name="Ví", icon="wallet", created_at=now)
    loc = Location(id=2, name="Tòa A", created_at=now)
    post = Post(
        id=77,
        user_id=10,
        type=PostType.LOST,
        title="Tiêu đề cũ",
        description="Mô tả cũ",
        status=PostStatus.APPROVED,
        category_id=1,
        location_id=2,
        category=cat,
        location=loc,
        author=owner,
        images=[],
        event_time=now,
        created_at=now,
        updated_at=now,
    )

    # 1. Non-owner cannot update
    db.get.side_effect = lambda model, id_: post if model == Post else None
    with pytest.raises(ForbiddenException):
        PostService.update_post(
            db=db,
            post_id=77,
            req=UpdatePostRequest(title="Mới"),
            current_user=other,
        )

    # 2. Cannot update resolved post
    post.status = PostStatus.RESOLVED
    with pytest.raises(ConflictException):
        PostService.update_post(
            db=db,
            post_id=77,
            req=UpdatePostRequest(title="Mới"),
            current_user=owner,
        )

    # 3. Owner can update approved post -> changes to PENDING
    post.status = PostStatus.APPROVED
    db.get.side_effect = lambda model, id_: post if model == Post else (cat if model == Category else loc)
    mock_query_exec = Mock()
    mock_query_exec.unique.return_value.one.return_value = post
    db.scalars.return_value = mock_query_exec

    res = PostService.update_post(
        db=db,
        post_id=77,
        req=UpdatePostRequest(title="Tiêu đề mới cập nhật"),
        current_user=owner,
    )
    assert post.title == "Tiêu đề mới cập nhật"
    assert post.status == PostStatus.PENDING
    assert res.is_owner is True


def test_delete_post_service_unit():
    from unittest.mock import Mock

    import pytest

    from app.core.errors import ConflictException, ForbiddenException
    from app.models.post import Post, PostStatus
    from app.models.user import User, UserRole
    from app.services.post_service import PostService

    db = Mock()
    owner = User(id=10, email="owner@caothang.edu.vn", role=UserRole.STUDENT)
    other = User(id=99, email="other@caothang.edu.vn", role=UserRole.STUDENT)
    admin = User(id=1, email="admin@caothang.edu.vn", role=UserRole.ADMIN)

    post = Post(id=77, user_id=10, status=PostStatus.APPROVED)
    db.scalar.return_value = post

    # 1. Non-owner cannot delete
    with pytest.raises(ForbiddenException):
        PostService.delete_post(db=db, post_id=77, current_user=other)

    # 2. Cannot delete resolved post
    post.status = PostStatus.RESOLVED
    with pytest.raises(ConflictException):
        PostService.delete_post(db=db, post_id=77, current_user=owner)

    # 3. Owner can delete non-resolved post
    post.status = PostStatus.APPROVED
    res = PostService.delete_post(db=db, post_id=77, current_user=owner)
    assert "thành công" in res["message"]
    db.delete.assert_called_with(post)

    # 4. Admin can also delete
    post.status = PostStatus.APPROVED
    res_admin = PostService.delete_post(db=db, post_id=77, current_user=admin)
    assert "thành công" in res_admin["message"]


def test_close_post_service_unit():
    from unittest.mock import Mock

    import pytest

    from app.core.errors import ConflictException, ForbiddenException
    from app.models.category import Category
    from app.models.location import Location
    from app.models.post import Post, PostStatus, PostType
    from app.models.user import User, UserRole
    from app.services.post_service import PostService

    db = Mock()
    now = datetime.now(UTC)
    owner = User(id=10, email="owner@caothang.edu.vn", role=UserRole.STUDENT, full_name="A")
    other = User(id=99, email="other@caothang.edu.vn", role=UserRole.STUDENT, full_name="B")
    cat = Category(id=1, name="Ví", icon="wallet", created_at=now)
    loc = Location(id=2, name="Tòa A", created_at=now)
    post = Post(
        id=77,
        user_id=10,
        type=PostType.LOST,
        title="Tiêu đề",
        description="Mô tả",
        status=PostStatus.APPROVED,
        category=cat,
        location=loc,
        author=owner,
        images=[],
        event_time=now,
        created_at=now,
        updated_at=now,
    )
    db.scalar.return_value = post

    # 1. Non-owner cannot close
    with pytest.raises(ForbiddenException):
        PostService.close_post(db=db, post_id=77, current_user=other)

    # 2. Cannot close resolved post
    post.status = PostStatus.RESOLVED
    with pytest.raises(ConflictException):
        PostService.close_post(db=db, post_id=77, current_user=owner)

    # 3. Owner can close approved post
    post.status = PostStatus.APPROVED
    claim_mock = Mock()
    claim_mock.all.return_value = []
    post_mock = Mock()
    post_mock.unique.return_value.one.return_value = post
    db.scalars.side_effect = [claim_mock, post_mock]

    PostService.close_post(db=db, post_id=77, current_user=owner)
    assert post.status == PostStatus.CLOSED


def test_report_post_service_unit():
    from unittest.mock import Mock

    import pytest

    from app.core.errors import BadRequestException
    from app.models.post import Post, PostStatus
    from app.models.post_report import ReportReason
    from app.models.user import User
    from app.schemas.post import ReportPostRequest
    from app.services.post_service import PostService

    db = Mock()
    owner = User(id=10, email="owner@caothang.edu.vn")
    other = User(id=99, email="other@caothang.edu.vn")
    post = Post(id=77, user_id=10, status=PostStatus.APPROVED, report_count=0)

    # 1. Cannot report own post
    db.scalar.return_value = post
    with pytest.raises(BadRequestException):
        PostService.report_post(
            db=db,
            post_id=77,
            req=ReportPostRequest(reason=ReportReason.SPAM),
            current_user=owner,
        )

    # 2. Report by other user increments report_count
    db.scalar.side_effect = [post, None]
    res = PostService.report_post(
        db=db,
        post_id=77,
        req=ReportPostRequest(reason=ReportReason.SPAM, detail="Spam link"),
        current_user=other,
    )
    assert post.report_count == 1
    assert "thành công" in res["message"]


def test_comments_service_unit():
    from unittest.mock import Mock

    from app.models.post import Post, PostStatus
    from app.models.user import User
    from app.schemas.post import CreateCommentRequest
    from app.services.post_service import PostService

    db = Mock()
    now = datetime.now(UTC)
    user = User(id=20, email="commenter@caothang.edu.vn", full_name="Commenter")
    post = Post(id=77, user_id=10, status=PostStatus.APPROVED, title="Bài viết")
    db.scalar.return_value = post

    def refresh_comment(c):
        c.id = 1
        c.user = user
        c.created_at = now

    db.refresh.side_effect = refresh_comment

    res = PostService.create_comment(
        db=db,
        post_id=77,
        req=CreateCommentRequest(content="Món đồ này đẹp quá"),
        current_user=user,
    )
    assert res.content == "Món đồ này đẹp quá"
    assert res.user.full_name == "Commenter"
