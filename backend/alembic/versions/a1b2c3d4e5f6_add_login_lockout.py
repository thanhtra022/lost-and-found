"""add login lockout fields

Revision ID: a1b2c3d4e5f6
Revises: 6321d12644da
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision = "a1b2c3d4e5f6"
down_revision: str | Sequence[str] | None = "6321d12644da"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column(
        "users",
        sa.Column(
            "failed_login_attempts",
            sa.Integer(),
            nullable=False,
            server_default="0",
        ),
    )
    op.add_column(
        "users",
        sa.Column(
            "lockout_until",
            sa.DateTime(timezone=True),
            nullable=True,
        ),
    )


def downgrade() -> None:
    op.drop_column("users", "lockout_until")
    op.drop_column("users", "failed_login_attempts")