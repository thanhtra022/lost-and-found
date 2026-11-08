from datetime import datetime
from typing import Any

from pydantic import BaseModel, ConfigDict


class NotificationResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    user_id: int
    type: str
    title: str
    body: str
    data: dict[str, Any] | None = None
    is_read: bool
    created_at: datetime


class UnreadCountResponse(BaseModel):
    count: int

