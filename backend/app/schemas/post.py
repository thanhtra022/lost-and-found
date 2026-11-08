from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.models.post import PostStatus, PostType
from app.models.post_report import ReportReason
from app.schemas.master import CategoryResponse, LocationResponse


class PostAuthorResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    full_name: str
    avatar_url: str | None = None
    reputation_score: int = 0

    @field_validator("reputation_score", mode="before")
    @classmethod
    def set_reputation_score(cls, v: object) -> int:
        return v if isinstance(v, int) else 0


class PostImageResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    url: str
    public_id: str
    sort_order: int


class PostListItemResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    user_id: int
    type: PostType
    title: str
    description: str
    event_time: datetime
    storage_note: str | None = None
    contact_phone: str | None = None
    status: PostStatus
    bumped_at: datetime | None = None
    created_at: datetime
    updated_at: datetime

    category: CategoryResponse
    location: LocationResponse
    author: PostAuthorResponse
    images: list[PostImageResponse] = []


class PostDetailResponse(PostListItemResponse):
    secret_details: str | None = None
    is_owner: bool = False
    is_bookmarked: bool = False
    has_claimed: bool = False
    my_claim_status: str | None = None
    reject_reason: str | None = None


class PaginatedPostsResponse(BaseModel):
    items: list[PostListItemResponse]
    page: int = Field(ge=1)
    limit: int = Field(ge=1, le=50)
    total: int


class BookmarkToggleResponse(BaseModel):
    bookmarked: bool
    message: str


class CreatePostImageRequest(BaseModel):
    url: str = Field(min_length=1, max_length=500)
    public_id: str = Field(min_length=1, max_length=255)
    sort_order: int = Field(default=0, ge=0)


class CreatePostRequest(BaseModel):
    type: PostType
    title: str = Field(min_length=2, max_length=150)
    description: str = Field(min_length=1)
    category_id: int = Field(gt=0)
    location_id: int = Field(gt=0)
    event_time: datetime
    storage_note: str | None = Field(default=None, max_length=255)
    contact_phone: str | None = Field(default=None, max_length=20)
    secret_details: str | None = None
    images: list[CreatePostImageRequest] = Field(default_factory=list, max_length=4)


class UpdatePostRequest(BaseModel):
    title: str | None = Field(default=None, min_length=2, max_length=150)
    description: str | None = Field(default=None, min_length=1)
    category_id: int | None = Field(default=None, gt=0)
    location_id: int | None = Field(default=None, gt=0)
    event_time: datetime | None = None
    storage_note: str | None = Field(default=None, max_length=255)
    contact_phone: str | None = Field(default=None, max_length=20)
    secret_details: str | None = None
    images: list[CreatePostImageRequest] | None = Field(default=None, max_length=4)


class ReportPostRequest(BaseModel):
    reason: ReportReason
    detail: str | None = None


class CreateCommentRequest(BaseModel):
    content: str = Field(min_length=1, max_length=500)


class CommentResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    post_id: int
    user_id: int
    content: str
    created_at: datetime
    user: PostAuthorResponse
