"""add missing tables and columns

Revision ID: 73a45c95baee
Revises: 1d848999432f
Create Date: 2026-11-08 23:30:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "73a45c95baee"
down_revision: str | Sequence[str] | None = "1d848999432f"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    # 1. Update users table: add reputation_score
    op.add_column("users", sa.Column("reputation_score", sa.Integer(), nullable=False, server_default="0"))

    # 2. Update posts table: add missing columns and index
    op.add_column(
        "posts",
        sa.Column("is_handed_to_office", sa.Boolean(), nullable=False, server_default=sa.text("0")),
    )
    op.add_column("posts", sa.Column("handed_over_office_name", sa.String(length=255), nullable=True))
    op.add_column("posts", sa.Column("report_count", sa.Integer(), nullable=False, server_default="0"))
    op.add_column("posts", sa.Column("archived_at", sa.DateTime(timezone=True), nullable=True))
    op.alter_column(
        "posts",
        "status",
        existing_type=sa.Enum("PENDING", "APPROVED", "REJECTED", "RESOLVED", "CLOSED", name="poststatus"),
        type_=sa.Enum("PENDING", "APPROVED", "REJECTED", "RESOLVED", "CLOSED", "ARCHIVED", name="poststatus"),
        existing_nullable=False,
    )
    op.create_index(
        "ix_posts_feed_filter",
        "posts",
        ["status", "type", "category_id", "location_id", "created_at"],
        unique=False,
    )

    # 3. Create claim_requests table
    op.create_table(
        "claim_requests",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("post_id", sa.Integer(), nullable=False),
        sa.Column("claimant_id", sa.Integer(), nullable=False),
        sa.Column("description", sa.Text(), nullable=False),
        sa.Column("evidence_images", sa.JSON(), nullable=True),
        sa.Column(
            "status",
            sa.Enum("PENDING", "ACCEPTED", "REJECTED", "CANCELLED", name="claimstatus"),
            nullable=False,
        ),
        sa.Column("admin_note", sa.Text(), nullable=True),
        sa.Column("resolved_by", sa.Integer(), nullable=True),
        sa.Column("resolved_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("handover_code", sa.String(length=10), nullable=True),
        sa.Column("handover_proof_image", sa.String(length=500), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.ForeignKeyConstraint(["claimant_id"], ["users.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["post_id"], ["posts.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["resolved_by"], ["users.id"], ondelete="SET NULL"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(op.f("ix_claim_requests_id"), "claim_requests", ["id"], unique=False)
    op.create_index(op.f("ix_claim_requests_post_id"), "claim_requests", ["post_id"], unique=False)
    op.create_index(op.f("ix_claim_requests_claimant_id"), "claim_requests", ["claimant_id"], unique=False)
    op.create_index(op.f("ix_claim_requests_status"), "claim_requests", ["status"], unique=False)
    op.create_index(
        "ix_claim_requests_post_status",
        "claim_requests",
        ["post_id", "status"],
        unique=False,
    )

    # 4. Create post_bookmarks table
    op.create_table(
        "post_bookmarks",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("post_id", sa.Integer(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.ForeignKeyConstraint(["post_id"], ["posts.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("user_id", "post_id", name="uq_post_bookmark_user_post"),
    )
    op.create_index(op.f("ix_post_bookmarks_id"), "post_bookmarks", ["id"], unique=False)
    op.create_index(op.f("ix_post_bookmarks_post_id"), "post_bookmarks", ["post_id"], unique=False)
    op.create_index(op.f("ix_post_bookmarks_user_id"), "post_bookmarks", ["user_id"], unique=False)

    # 5. Create post_comments table
    op.create_table(
        "post_comments",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("post_id", sa.Integer(), nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("content", sa.String(length=500), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.ForeignKeyConstraint(["post_id"], ["posts.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(op.f("ix_post_comments_id"), "post_comments", ["id"], unique=False)
    op.create_index(op.f("ix_post_comments_post_id"), "post_comments", ["post_id"], unique=False)
    op.create_index(op.f("ix_post_comments_user_id"), "post_comments", ["user_id"], unique=False)

    # 6. Create post_reports table
    op.create_table(
        "post_reports",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("post_id", sa.Integer(), nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("reason", sa.Enum("SPAM", "SCAM", "SENSITIVE", "OTHER", name="reportreason"), nullable=False),
        sa.Column("detail", sa.Text(), nullable=True),
        sa.Column(
            "status",
            sa.Enum("OPEN", "REVIEWED", "DISMISSED", name="reportstatus"),
            nullable=False,
        ),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.ForeignKeyConstraint(["post_id"], ["posts.id"], ondelete="CASCADE"),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("post_id", "user_id", name="uq_post_report_post_user"),
    )
    op.create_index(op.f("ix_post_reports_id"), "post_reports", ["id"], unique=False)
    op.create_index(op.f("ix_post_reports_post_id"), "post_reports", ["post_id"], unique=False)
    op.create_index(op.f("ix_post_reports_user_id"), "post_reports", ["user_id"], unique=False)
    op.create_index(op.f("ix_post_reports_status"), "post_reports", ["status"], unique=False)

    # 7. Create notifications table
    op.create_table(
        "notifications",
        sa.Column("id", sa.Integer(), autoincrement=True, nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("type", sa.String(length=50), nullable=False),
        sa.Column("title", sa.String(length=200), nullable=False),
        sa.Column("body", sa.String(length=500), nullable=False),
        sa.Column("data", sa.JSON(), nullable=True),
        sa.Column("is_read", sa.Boolean(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), server_default=sa.text("now()"), nullable=False),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], ondelete="CASCADE"),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(op.f("ix_notifications_id"), "notifications", ["id"], unique=False)
    op.create_index(op.f("ix_notifications_user_id"), "notifications", ["user_id"], unique=False)
    op.create_index(op.f("ix_notifications_is_read"), "notifications", ["is_read"], unique=False)
    op.create_index(
        "ix_notifications_user_read",
        "notifications",
        ["user_id", "is_read"],
        unique=False,
    )


def downgrade() -> None:
    op.drop_index("ix_notifications_user_read", table_name="notifications")
    op.drop_index(op.f("ix_notifications_is_read"), table_name="notifications")
    op.drop_index(op.f("ix_notifications_user_id"), table_name="notifications")
    op.drop_index(op.f("ix_notifications_id"), table_name="notifications")
    op.drop_table("notifications")

    op.drop_index(op.f("ix_post_reports_status"), table_name="post_reports")
    op.drop_index(op.f("ix_post_reports_user_id"), table_name="post_reports")
    op.drop_index(op.f("ix_post_reports_post_id"), table_name="post_reports")
    op.drop_index(op.f("ix_post_reports_id"), table_name="post_reports")
    op.drop_table("post_reports")

    op.drop_index(op.f("ix_post_comments_user_id"), table_name="post_comments")
    op.drop_index(op.f("ix_post_comments_post_id"), table_name="post_comments")
    op.drop_index(op.f("ix_post_comments_id"), table_name="post_comments")
    op.drop_table("post_comments")

    op.drop_index(op.f("ix_post_bookmarks_user_id"), table_name="post_bookmarks")
    op.drop_index(op.f("ix_post_bookmarks_post_id"), table_name="post_bookmarks")
    op.drop_index(op.f("ix_post_bookmarks_id"), table_name="post_bookmarks")
    op.drop_table("post_bookmarks")

    op.drop_index("ix_claim_requests_post_status", table_name="claim_requests")
    op.drop_index(op.f("ix_claim_requests_status"), table_name="claim_requests")
    op.drop_index(op.f("ix_claim_requests_claimant_id"), table_name="claim_requests")
    op.drop_index(op.f("ix_claim_requests_post_id"), table_name="claim_requests")
    op.drop_index(op.f("ix_claim_requests_id"), table_name="claim_requests")
    op.drop_table("claim_requests")

    op.drop_index("ix_posts_feed_filter", table_name="posts")
    op.alter_column(
        "posts",
        "status",
        existing_type=sa.Enum("PENDING", "APPROVED", "REJECTED", "RESOLVED", "CLOSED", "ARCHIVED", name="poststatus"),
        type_=sa.Enum("PENDING", "APPROVED", "REJECTED", "RESOLVED", "CLOSED", name="poststatus"),
        existing_nullable=False,
    )
    op.drop_column("posts", "archived_at")
    op.drop_column("posts", "report_count")
    op.drop_column("posts", "handed_over_office_name")
    op.drop_column("posts", "is_handed_to_office")

    op.drop_column("users", "reputation_score")
