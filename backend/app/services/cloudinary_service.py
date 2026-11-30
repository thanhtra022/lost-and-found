import logging
import uuid

import cloudinary
import cloudinary.uploader
from fastapi import UploadFile

from app.core.config import settings
from app.core.errors import BadRequestException, ForbiddenException
from app.models.post import Post
from app.models.post_image import PostImage
from app.models.user import User, UserRole

logger = logging.getLogger("cloudinary_service")

if settings.CLOUDINARY_CLOUD_NAME and settings.CLOUDINARY_API_KEY and settings.CLOUDINARY_API_SECRET:
    cloudinary.config(
        cloud_name=settings.CLOUDINARY_CLOUD_NAME,
        api_key=settings.CLOUDINARY_API_KEY,
        api_secret=settings.CLOUDINARY_API_SECRET,
        secure=True,
    )


class CloudinaryService:
    ALLOWED_MIME_TYPES = {"image/jpeg", "image/png", "image/webp", "image/jpg"}
    MAX_FILE_SIZE = 5 * 1024 * 1024

    @classmethod
    async def upload_image(cls, file: UploadFile, current_user: User) -> dict[str, str]:
        content_type = file.content_type or ""
        if content_type.lower() not in cls.ALLOWED_MIME_TYPES:
            raise BadRequestException(
                code="INVALID_IMAGE_TYPE",
                message="Chỉ chấp nhận định dạng ảnh JPG, PNG hoặc WebP",
            )

        contents = await file.read()
        if len(contents) > cls.MAX_FILE_SIZE:
            raise BadRequestException(
                code="FILE_TOO_LARGE",
                message="Kích thước ảnh tối đa là 5MB",
            )

        user_folder = f"lostfound/users/{current_user.id}"
        if not (settings.CLOUDINARY_CLOUD_NAME and settings.CLOUDINARY_API_KEY and settings.CLOUDINARY_API_SECRET):
            mock_id = f"{user_folder}/{uuid.uuid4()}"
            logger.info("Dev mock image upload: %s", mock_id)
            return {
                "secure_url": f"https://res.cloudinary.com/caothang/image/upload/v1/{mock_id}.webp",
                "public_id": mock_id,
            }

        try:
            result = cloudinary.uploader.upload(
                contents,
                public_id=f"{user_folder}/{uuid.uuid4()}",
                format="webp",
                quality="auto",
            )
            return {
                "secure_url": result.get("secure_url"),
                "public_id": result.get("public_id"),
            }
        except Exception as e:
            logger.error("Cloudinary upload failed: %s", str(e))
            raise BadRequestException(
                code="UPLOAD_FAILED",
                message="Tải ảnh lên máy chủ thất bại. Vui lòng thử lại sau",
            ) from e

    @classmethod
    def delete_image(cls, public_id: str, current_user: User, db_session) -> None:
        is_admin = current_user.role == UserRole.ADMIN

        if not is_admin:
            is_avatar = current_user.avatar_url and public_id in current_user.avatar_url
            is_temporary_upload = public_id.startswith(f"lostfound/users/{current_user.id}/")

            from sqlalchemy import select

            stmt = (
                select(PostImage)
                .join(Post, PostImage.post_id == Post.id)
                .where(PostImage.public_id == public_id, Post.user_id == current_user.id)
            )
            is_post_owner = db_session.scalar(stmt) is not None

            if not is_avatar and not is_post_owner and not is_temporary_upload:
                raise ForbiddenException(
                    code="FORBIDDEN",
                    message="Bạn không có quyền xóa bức ảnh này",
                )

        if settings.CLOUDINARY_CLOUD_NAME and settings.CLOUDINARY_API_KEY:
            try:
                result = cloudinary.uploader.destroy(public_id)
                if result.get("result") not in {"ok", "not found"}:
                    raise BadRequestException(
                        code="DELETE_FAILED",
                        message="Không thể xóa ảnh. Vui lòng thử lại sau",
                    )
            except Exception as e:
                logger.error("Cloudinary destroy failed: %s", str(e))
                if isinstance(e, BadRequestException):
                    raise
                raise BadRequestException(
                    code="DELETE_FAILED",
                    message="Không thể xóa ảnh. Vui lòng thử lại sau",
                ) from e

    @classmethod
    def destroy_best_effort(cls, public_id: str) -> bool:
        """Xóa ảnh trên Cloudinary theo chế độ best-effort khi dọn dẹp bài viết."""
        if not public_id:
            return False
        if not (settings.CLOUDINARY_CLOUD_NAME and settings.CLOUDINARY_API_KEY and settings.CLOUDINARY_API_SECRET):
            logger.info("Dev mock image destroy: %s", public_id)
            return True
        try:
            result = cloudinary.uploader.destroy(public_id)
            return result.get("result") in {"ok", "not found"}
        except Exception as e:
            logger.warning("Best-effort Cloudinary destroy failed for %s: %s", public_id, str(e))
            return False
