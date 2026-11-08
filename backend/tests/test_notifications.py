from datetime import datetime, timezone
from unittest.mock import Mock
from app.models.notification import Notification
from app.services.notification_service import NotificationService


def test_notification_service_create():
    db = Mock()
    notif = NotificationService.create(
        db=db,
        user_id=1,
        type="post_approved",
        title="Duyệt bài",
        body="Bài viết đã được duyệt",
        data={"post_id": 10},
    )
    assert notif.user_id == 1
    assert notif.type == "post_approved"
    assert notif.is_read is False
    assert db.add.called
    assert db.commit.called

