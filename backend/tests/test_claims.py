from datetime import UTC
from unittest.mock import Mock

import pytest

from app.core.errors import BadRequestException
from app.models.post import Post, PostStatus
from app.services.claim_service import ClaimService


def test_create_claim_validates_own_post():
    db = Mock()
    post = Post(id=1, user_id=10, status=PostStatus.APPROVED)
    db.scalar.return_value = post

    # Tác giả bài viết không thể tự claim đồ của mình
    with pytest.raises(BadRequestException) as exc:
        ClaimService.create_claim(db=db, post_id=1, claimant_id=10, description="Đồ của tôi")
    assert exc.value.code == "CANNOT_CLAIM_OWN_POST"


def test_generate_handover_code():
    code = ClaimService.generate_handover_code()
    assert len(code) == 6
    assert code.isdigit()


def test_admin_statistics_endpoint():
    from app.models.post import PostStatus
    from app.models.user import User, UserRole
    from app.routers.admin import get_admin_statistics

    db = Mock()
    db.scalar.side_effect = [10, 6, 4, 3, 2, 5, 4]  # total_posts, lost, found, resolved, pending, users, claims
    db.execute.return_value.all.side_effect = [
        [(1, "Khu A - Tòa nhà A", 5), (2, "Căn tin", 3)],  # top_locations
        [(PostStatus.APPROVED, 6), (PostStatus.RESOLVED, 3)],  # by_status
        [(1, "Ví tiền", 5, 3, 2), (2, "Thẻ sinh viên", 3, 2, 1)],  # by_category
        [(1, "Khu A", 5, 3, 2), (2, "Căn tin", 3, 2, 1)],  # by_location
    ]

    admin_user = User(id=1, email="admin@caothang.edu.vn", role=UserRole.ADMIN)
    res = get_admin_statistics(_admin=admin_user, db=db)

    assert res.total_posts == 10
    assert res.total_lost == 6
    assert res.total_found == 4
    assert res.total_resolved == 3
    assert res.resolved_rate == 30.0
    assert len(res.top_locations) == 2
    assert len(res.by_status) == 2
    assert len(res.by_category) == 2
    assert len(res.by_location) == 2
    assert res.by_category[0].category_name == "Ví tiền"
    assert res.by_category[0].lost_count == 3


def test_admin_create_category():
    from datetime import datetime

    from app.models.user import User, UserRole
    from app.routers.admin import create_category
    from app.schemas.master import CreateCategoryRequest

    db = Mock()
    db.scalar.return_value = None  # no existing category

    def fake_refresh(instance):
        instance.id = 1
        instance.created_at = datetime.now(UTC)

    db.refresh.side_effect = fake_refresh

    admin_user = User(id=1, email="admin@caothang.edu.vn", role=UserRole.ADMIN)
    req = CreateCategoryRequest(name="Laptop", icon="laptop")

    res = create_category(req=req, _admin=admin_user, db=db)
    assert res.name == "Laptop"
    assert res.id == 1
    assert db.add.called
    assert db.commit.called
