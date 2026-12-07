from typing import Any

from sqlalchemy.orm import Session

from app.models.notification import Notification


class NotificationService:
    @staticmethod
    def create(
        db: Session,
        user_id: int,
        type: str,
        title: str,
        body: str,
        data: dict[str, Any] | None = None,
        auto_commit: bool = False,
    ) -> Notification:
        notif = Notification(
            user_id=user_id,
            type=type,
            title=title,
            body=body,
            data=data,
            is_read=False,
        )
        db.add(notif)
        if auto_commit:
            db.commit()
            db.refresh(notif)
        else:
            db.flush()
        return notif
