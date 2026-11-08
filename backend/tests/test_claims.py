from datetime import datetime, timezone
from unittest.mock import Mock
import pytest

from app.core.errors import BadRequestException
from app.models.claim_request import ClaimRequest, ClaimStatus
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
