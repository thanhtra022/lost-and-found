import random
import string
from datetime import UTC, datetime
from typing import Any

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.errors import BadRequestException, ConflictException, NotFoundException
from app.models.claim_request import ClaimRequest, ClaimStatus
from app.models.post import Post, PostStatus
from app.models.user import User
from app.services.notification_service import NotificationService


class ClaimService:
    @staticmethod
    def generate_handover_code() -> str:
        return "".join(random.choices(string.digits, k=6))

    @staticmethod
    def create_claim(
        db: Session,
        post_id: int,
        claimant_id: int,
        description: str,
        evidence_images: list[dict[str, Any]] | None = None,
    ) -> ClaimRequest:
        post = db.scalar(select(Post).where(Post.id == post_id))
        if not post:
            raise NotFoundException(code="POST_NOT_FOUND", message="Không tìm thấy bài viết")

        if post.status != PostStatus.APPROVED:
            raise BadRequestException(
                code="POST_NOT_AVAILABLE", message="Bài viết không ở trạng thái tiếp nhận yêu cầu"
            )

        if post.user_id == claimant_id:
            raise BadRequestException(
                code="CANNOT_CLAIM_OWN_POST", message="Bạn không thể nhận lại đồ do chính mình đăng"
            )

        existing = db.scalar(
            select(ClaimRequest).where(
                ClaimRequest.post_id == post_id,
                ClaimRequest.claimant_id == claimant_id,
                ClaimRequest.status.in_([ClaimStatus.PENDING, ClaimStatus.ACCEPTED]),
            )
        )
        if existing:
            raise ConflictException(code="CLAIM_ALREADY_EXISTS", message="Bạn đã gửi yêu cầu nhận lại món đồ này rồi")

        claim = ClaimRequest(
            post_id=post_id,
            claimant_id=claimant_id,
            description=description.strip(),
            evidence_images=evidence_images or [],
            status=ClaimStatus.PENDING,
        )
      
        db.add(claim)
        db.flush();
        # Thông báo cho người nhặt được đồ
        NotificationService.create(
            db,
            user_id=post.user_id,
            type="claim_received",
            title="Có người nhận đồ của bạn",
            body=f"Có người vừa gửi yêu cầu nhận lại món đồ trong bài '{post.title}'.",
            data={"post_id": post.id, "claim_id": claim.id},
        )
        db.commit()
        db.refresh(claim)
        return claim

    @staticmethod
    def accept_claim(
        db: Session,
        claim_id: int,
        admin_id: int,
        admin_note: str | None = None,
    ) -> ClaimRequest:
        """Bước 1: Admin duyệt minh chứng & cấp mã nhận đồ cho sinh viên (Chờ trao trả)"""
        claim = db.scalar(select(ClaimRequest).where(ClaimRequest.id == claim_id).with_for_update())
        if not claim:
            raise NotFoundException(code="CLAIM_NOT_FOUND", message="Không tìm thấy yêu cầu nhận đồ")

        if claim.status != ClaimStatus.PENDING:
            raise ConflictException(code="CLAIM_NOT_PENDING", message="Đơn nhận đồ này đã được xử lý trước đó")

        post = db.scalar(select(Post).where(Post.id == claim.post_id).with_for_update())
        if not post:
            raise NotFoundException(code="POST_NOT_FOUND", message="Không tìm thấy bài viết tương ứng")

        if post.status == PostStatus.RESOLVED:
            raise ConflictException(
                code="POST_ALREADY_RESOLVED", message="Món đồ này đã được trao trả cho người khác rồi"
            )

        if post.status == PostStatus.HANDOVER_PENDING:
            raise ConflictException(
                code="POST_ALREADY_HANDOVER_PENDING",
                message="Món đồ này đang trong quá trình trao trả cho một yêu cầu khác",
            )

        if post.status != PostStatus.APPROVED:
            raise ConflictException(
                code="POST_NOT_APPROVED",
                message="Món đồ này chưa được duyệt để nhận lại"
            )

        handover_code = ClaimService.generate_handover_code()
        claim.status = ClaimStatus.ACCEPTED
        claim.handover_code = handover_code
        claim.admin_note = admin_note
        claim.resolved_by = admin_id
        claim.resolved_at = datetime.now(UTC)

        # Chuyển bài viết sang CHỜ TRAO TRẢ (chưa hoàn tất trao trả)
        post.status = PostStatus.HANDOVER_PENDING

        NotificationService.create(
            db,
            user_id=claim.claimant_id,
            type="claim_accepted",
            title="Đơn nhận đồ được chấp thuận minh chứng!",
            body=f"Minh chứng bài '{post.title}' của bạn đã khớp! Mã nhận đồ tại quầy là: {handover_code}. Vui lòng mang thẻ SV/CCCD đến nhận đồ.",
            data={"post_id": post.id, "claim_id": claim.id, "handover_code": handover_code},
        )

        db.commit()
        db.refresh(claim)
        return claim

    @staticmethod
    def reject_claim(
        db: Session,
        claim_id: int,
        admin_id: int,
        reason: str,
    ) -> ClaimRequest:
        claim = db.scalar(
            select(ClaimRequest)
            .where(ClaimRequest.id == claim_id)
            .with_for_update()
        )

        if not claim:
            raise NotFoundException(
                code="CLAIM_NOT_FOUND",
                message="Không tìm thấy yêu cầu nhận đồ",
            )

        if claim.status != ClaimStatus.PENDING:
            raise ConflictException(
                code="CLAIM_NOT_PENDING",
                message="Chỉ có thể từ chối yêu cầu đang chờ đối chiếu",
            )

        reason = reason.strip()
        if not reason:
            raise BadRequestException(
                code="REJECT_REASON_REQUIRED",
                message="Vui lòng nhập lý do từ chối",
            )

        claim.status = ClaimStatus.REJECTED
        claim.admin_note = reason
        claim.resolved_by = admin_id
        claim.resolved_at = datetime.now(UTC)

        post = db.scalar(select(Post).where(Post.id == claim.post_id))
        if post:
            NotificationService.create(
                db,
                user_id=claim.claimant_id,
                type="claim_rejected",
                title="Yêu cầu nhận đồ bị từ chối",
                body=f"Yêu cầu nhận lại món đồ trong bài '{post.title}' đã bị từ chối: {reason}",
                data={"post_id": post.id, "claim_id": claim.id},
            )

        db.commit()
        db.refresh(claim)
        return claim

    @staticmethod
    def confirm_handover(
        db: Session,
        claim_id: int,
        admin_id: int,
        handover_code: str,
        handover_proof_image: str | None = None,
        admin_note: str | None = None,
    ) -> ClaimRequest:
        """Bước 2: Sinh viên đến quầy đối chiếu mã -> Xác nhận đã trao trả thành công"""
        claim = db.scalar(select(ClaimRequest).where(ClaimRequest.id == claim_id).with_for_update())
        if not claim:
            raise NotFoundException(code="CLAIM_NOT_FOUND", message="Không tìm thấy yêu cầu nhận đồ")

        if claim.status != ClaimStatus.ACCEPTED:
            raise ConflictException(
                code="CLAIM_NOT_ACCEPTED",
                message="Đơn nhận đồ này chưa được chấp thuận minh chứng trước đó",
            )

        post = db.scalar(select(Post).where(Post.id == claim.post_id).with_for_update())
        if not post:
            raise NotFoundException(code="POST_NOT_FOUND", message="Không tìm thấy bài viết tương ứng")

        if post.status == PostStatus.RESOLVED:
            raise ConflictException(code="POST_ALREADY_RESOLVED", message="Món đồ này đã hoàn tất trao trả rồi")

        # Kiểm tra mã nhận đồ
        if not claim.handover_code or claim.handover_code.strip().upper() != handover_code.strip().upper():
            raise BadRequestException(
                code="INVALID_HANDOVER_CODE", message="Mã nhận đồ không chính xác. Vui lòng đối chiếu lại."
            )

        claim.status = ClaimStatus.COMPLETED
        claim.handover_proof_image = handover_proof_image or claim.handover_proof_image
        claim.admin_note = admin_note or claim.admin_note
        claim.resolved_by = admin_id
        claim.resolved_at = datetime.now(UTC)

        # Bài đăng chính thức sang RESOLVED
        post.status = PostStatus.RESOLVED

        # Cộng +10 điểm uy tín cho người đăng nhặt đồ
        finder = db.scalar(select(User).where(User.id == post.user_id))
        if finder:
            finder.reputation_score = (finder.reputation_score or 0) + 10

        # Tự động từ chối các đơn pending khác cùng post
        other_claims = db.scalars(
            select(ClaimRequest).where(
                ClaimRequest.post_id == post.id,
                ClaimRequest.id != claim.id,
                ClaimRequest.status == ClaimStatus.PENDING,
            )
        ).all()

        for other in other_claims:
            other.status = ClaimStatus.REJECTED
            other.admin_note = "Món đồ đã được trao trả cho chủ nhân hợp lệ."
            NotificationService.create(
                db,
                user_id=other.claimant_id,
                type="claim_rejected",
                title="Đơn nhận đồ bị từ chối",
                body=f"Món đồ trong bài '{post.title}' đã được trao trả cho chủ sở hữu.",
                data={"post_id": post.id, "claim_id": other.id},
            )

        # Thông báo hoàn tất cho người nhận và người nhặt
        NotificationService.create(
            db,
            user_id=claim.claimant_id,
            type="handover_completed",
            title="Trao trả đồ vật thành công!",
            body=f"Bạn đã nhận lại món đồ trong bài '{post.title}'. Chúc bạn một ngày tốt lành!",
            data={"post_id": post.id, "claim_id": claim.id},
        )

        if post.user_id != claim.claimant_id:
            NotificationService.create(
                db,
                user_id=post.user_id,
                type="handover_completed",
                title="Đồ vật bạn nhặt được đã trao trả thành công!",
                body=f"Món đồ trong bài '{post.title}' đã được trao trả. Bạn được cộng +10 điểm uy tín!",
                data={"post_id": post.id, "claim_id": claim.id},
            )

        db.commit()
        db.refresh(claim)
        return claim

    @staticmethod
    def cancel_handover(
        db: Session,
        claim_id: int,
        admin_id: int,
        reason: str | None = None,
    ) -> ClaimRequest:
        """Hủy duyệt trao trả (khi sinh viên không đến nhận hoặc có sự cố) -> Mở lại bài viết"""
        claim = db.scalar(select(ClaimRequest).where(ClaimRequest.id == claim_id).with_for_update())
        if not claim:
            raise NotFoundException(code="CLAIM_NOT_FOUND", message="Không tìm thấy yêu cầu nhận đồ")

        if claim.status != ClaimStatus.ACCEPTED:
            raise ConflictException(code="CLAIM_NOT_ACCEPTED", message="Đơn nhận đồ không ở trạng thái chờ trao trả")

        post = db.scalar(select(Post).where(Post.id == claim.post_id).with_for_update())
        if not post:
            raise NotFoundException(code="POST_NOT_FOUND", message="Không tìm thấy bài viết tương ứng")

        claim.status = ClaimStatus.CANCELLED
        claim.admin_note = reason or "Đã hủy do quá hạn nhận đồ hoặc thông tin không khớp tại quầy"
        claim.resolved_by = admin_id
        claim.resolved_at = datetime.now(UTC)

        # Mở lại bài viết để người khác có thể yêu cầu nhận lại
        post.status = PostStatus.APPROVED

        NotificationService.create(
            db,
            user_id=claim.claimant_id,
            type="handover_cancelled",
            title="Hủy đơn nhận đồ",
            body=f"Yêu cầu nhận đồ cho bài '{post.title}' đã bị hủy: {claim.admin_note}",
            data={"post_id": post.id, "claim_id": claim.id},
        )

        db.commit()
        db.refresh(claim)
        return claim

    @staticmethod
    def resolve_handover(
        db: Session,
        claim_id: int,
        admin_id: int,
        handover_proof_image: str | None = None,
        admin_note: str | None = None,
    ) -> ClaimRequest:
        # Atomic lock post with for update
        claim = db.scalar(select(ClaimRequest).where(ClaimRequest.id == claim_id).with_for_update())
        if not claim:
            raise NotFoundException(code="CLAIM_NOT_FOUND", message="Không tìm thấy yêu cầu nhận đồ")

        if claim.status != ClaimStatus.PENDING:
            raise ConflictException(code="CLAIM_NOT_PENDING", message="Đơn nhận đồ này đã được xử lý trước đó")

        post = db.scalar(select(Post).where(Post.id == claim.post_id).with_for_update())
        if not post:
            raise NotFoundException(code="POST_NOT_FOUND", message="Không tìm thấy bài viết tương ứng")

        if post.status == PostStatus.RESOLVED:
            raise ConflictException(
                code="POST_ALREADY_RESOLVED", message="Món đồ này đã được trao trả cho người khác rồi"
            )

        # 1. Chấp thuận claim này + sinh mã handover
        handover_code = ClaimService.generate_handover_code()
        claim.status = ClaimStatus.ACCEPTED
        claim.handover_code = handover_code
        claim.handover_proof_image = handover_proof_image
        claim.admin_note = admin_note
        claim.resolved_by = admin_id
        claim.resolved_at = datetime.now(UTC)

        # 2. Khóa bài đăng sang RESOLVED
        post.status = PostStatus.RESOLVED

        # 3. Cộng +10 điểm uy tín cho người đăng nhặt đồ
        finder = db.scalar(select(User).where(User.id == post.user_id))
        if finder:
            finder.reputation_score = (finder.reputation_score or 0) + 10

        # 4. Tự động từ chối tất cả các đơn claim khác cùng post
        other_claims = db.scalars(
            select(ClaimRequest).where(
                ClaimRequest.post_id == post.id,
                ClaimRequest.id != claim.id,
                ClaimRequest.status == ClaimStatus.PENDING,
            )
        ).all()

        for other in other_claims:
            other.status = ClaimStatus.REJECTED
            other.admin_note = "Món đồ đã được trao trả cho chủ nhân hợp lệ khác."
            NotificationService.create(
                db,
                user_id=other.claimant_id,
                type="claim_rejected",
                title="Đơn nhận đồ bị từ chối",
                body=f"Món đồ trong bài '{post.title}' đã được trao trả cho chủ sở hữu khác.",
                data={"post_id": post.id, "claim_id": other.id},
            )

        # Thông báo cho người được nhận kèm mã bí mật
        NotificationService.create(
            db,
            user_id=claim.claimant_id,
            type="claim_accepted",
            title="Đơn nhận đồ được chấp thuận!",
            body=f"Mã nhận đồ tại quầy của bạn là: {handover_code}. Vui lòng mang thẻ SV/CCCD đến nhận đồ.",
            data={"post_id": post.id, "claim_id": claim.id, "handover_code": handover_code},
        )

        db.commit()
        db.refresh(claim)
        return claim


    @staticmethod
    def delete_finished_claim(
        db: Session,
        claim_id: int,
    ) -> dict[str, str]:
        """Xóa yêu cầu đã kết thúc (đã trao trả / từ chối / hủy) mà không ảnh hưởng tin đăng."""
        claim = db.scalar(
            select(ClaimRequest)
            .where(ClaimRequest.id == claim_id)
            .with_for_update()
        )
        if not claim:
            raise NotFoundException(
                code="CLAIM_NOT_FOUND",
                message="Không tìm thấy yêu cầu nhận đồ",
            )

        deletable_statuses = {
            ClaimStatus.COMPLETED,
            ClaimStatus.REJECTED,
            ClaimStatus.CANCELLED,
        }
        if claim.status not in deletable_statuses:
            raise ConflictException(
                code="CLAIM_NOT_DELETABLE",
                message="Chỉ có thể xóa yêu cầu đã trao trả, đã từ chối hoặc đã hủy",
            )

        db.delete(claim)
        db.commit()
        return {"message": "Đã xóa yêu cầu khỏi danh sách"}
