from datetime import datetime
from typing import Any

from pydantic import BaseModel, ConfigDict, Field,field_validator

from app.models.claim_request import ClaimStatus
from app.schemas.auth import UserResponse
from app.schemas.post import PostListItemResponse



class CreateClaimRequest(BaseModel):
    post_id: int
    description: str
    evidence_images: list[dict[str, Any]] | None = Field(default=None, max_length=4) 
    @field_validator("description")
    @classmethod
    def validate_description(cls, v: str) -> str:
        if not v.strip():
            raise ValueError("Mô tả không được để trống")
        if len(v) > 500:
            raise ValueError("Mô tả không được vượt quá 500 ký tự")
        return v 

class AcceptClaimRequest(BaseModel):
    admin_note: str | None = None


class ConfirmHandoverRequest(BaseModel):
    handover_code: str
    handover_proof_image: str | None = None
    admin_note: str | None = None


class RejectClaimRequest(BaseModel):
    admin_note: str = Field(min_length=1, max_length=500)


class ClaimResponseBase(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    post_id: int
    claimant_id: int
    description: str
    evidence_images: list[dict[str, Any]] | None = None
    handover_proof_image: str | None = None
    status: ClaimStatus
    admin_note: str | None = None
    resolved_by: int | None = None
    resolved_at: datetime | None = None
    created_at: datetime
    updated_at: datetime

    claimant: UserResponse | None = None
    post: PostListItemResponse | None = None


class ClaimResponse(ClaimResponseBase):
    handover_code: str | None = None


class AdminClaimResponse(ClaimResponseBase):
    pass

class AdminClaimPageResponse(BaseModel):
    items: list[AdminClaimResponse]
    total: int
    page: int
    limit: int

class AdminClaimCountsResponse(BaseModel):
    pending: int
    accepted: int