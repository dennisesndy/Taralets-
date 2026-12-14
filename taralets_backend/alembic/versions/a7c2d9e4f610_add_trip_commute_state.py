"""persist per-member and shared group commute state

Revision ID: a7c2d9e4f610
Revises: f1a2b3c4d5e6
Create Date: 2026-12-14
"""

from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

revision: str = "a7c2d9e4f610"
down_revision: Union[str, Sequence[str], None] = "f1a2b3c4d5e6"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table(
        "trip_commute_states",
        sa.Column("id", sa.String(), primary_key=True),
        sa.Column("trip_id", sa.String(), sa.ForeignKey("trips.id", ondelete="CASCADE"), nullable=False),
        sa.Column("member_plans", postgresql.JSONB(), nullable=False, server_default=sa.text("'{}'::jsonb")),
        sa.Column("destination", postgresql.JSONB(), nullable=True),
        sa.Column("routes", postgresql.JSONB(), nullable=False, server_default=sa.text("'[]'::jsonb")),
        sa.Column("recommendation_id", sa.String(), nullable=True),
        sa.Column("votes", postgresql.JSONB(), nullable=False, server_default=sa.text("'{}'::jsonb")),
        sa.Column("finalized_route_id", sa.String(), nullable=True),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.UniqueConstraint("trip_id", name="uq_trip_commute_state_trip"),
    )


def downgrade() -> None:
    op.drop_table("trip_commute_states")
