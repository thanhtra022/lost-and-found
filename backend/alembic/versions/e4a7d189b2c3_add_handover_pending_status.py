"""add handover_pending and completed status

Revision ID: e4a7d189b2c3
Revises: 73a45c95baee
Create Date: 2026-11-13 22:40:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "e4a7d189b2c3"
down_revision: str | Sequence[str] | None = "73a45c95baee"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.alter_column(
        "posts",
        "status",
        existing_type=sa.Enum("PENDING", "APPROVED", "REJECTED", "RESOLVED", "CLOSED", "ARCHIVED", name="poststatus"),
        type_=sa.Enum(
            "PENDING",
            "APPROVED",
            "REJECTED",
            "RESOLVED",
            "CLOSED",
            "ARCHIVED",
            "HANDOVER_PENDING",
            name="poststatus",
        ),
        existing_nullable=False,
    )
    op.alter_column(
        "claim_requests",
        "status",
        existing_type=sa.Enum("PENDING", "ACCEPTED", "REJECTED", "CANCELLED", name="claimstatus"),
        type_=sa.Enum("PENDING", "ACCEPTED", "REJECTED", "CANCELLED", "COMPLETED", name="claimstatus"),
        existing_nullable=False,
    )


def downgrade() -> None:
    op.alter_column(
        "claim_requests",
        "status",
        existing_type=sa.Enum("PENDING", "ACCEPTED", "REJECTED", "CANCELLED", "COMPLETED", name="claimstatus"),
        type_=sa.Enum("PENDING", "ACCEPTED", "REJECTED", "CANCELLED", name="claimstatus"),
        existing_nullable=False,
    )
    op.alter_column(
        "posts",
        "status",
        existing_type=sa.Enum(
            "PENDING",
            "APPROVED",
            "REJECTED",
            "RESOLVED",
            "CLOSED",
            "ARCHIVED",
            "HANDOVER_PENDING",
            name="poststatus",
        ),
        type_=sa.Enum("PENDING", "APPROVED", "REJECTED", "RESOLVED", "CLOSED", "ARCHIVED", name="poststatus"),
        existing_nullable=False,
    )
