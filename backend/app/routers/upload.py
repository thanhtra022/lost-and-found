from typing import Annotated

from fastapi import APIRouter, Depends, File, UploadFile
from sqlalchemy.orm import Session

from app.deps import get_current_user, get_db
from app.models.user import User
from app.schemas.auth import MessageResponse
from app.services.cloudinary_service import CloudinaryService

router = APIRouter(prefix="/upload", tags=["Upload"])


@router.post("/image")
async def upload_image(
    file: Annotated[UploadFile, File(...)],
    current_user: Annotated[User, Depends(get_current_user)],
) -> dict[str, str]:
    return await CloudinaryService.upload_image(file, current_user)


@router.delete("/image/{public_id:path}", response_model=MessageResponse)
def delete_image(
    public_id: str,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> MessageResponse:
    CloudinaryService.delete_image(public_id, current_user, db)
    return MessageResponse(message="Đã xóa ảnh thành công")
