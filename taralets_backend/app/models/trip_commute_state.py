from sqlalchemy import Column, DateTime, ForeignKey, String, UniqueConstraint, func
from sqlalchemy.dialects.postgresql import JSONB

from app.core.database import Base


class TripCommuteState(Base):
    """Shared post-meetup route state plus private per-member commute plans."""

    __tablename__ = "trip_commute_states"
    __table_args__ = (UniqueConstraint("trip_id", name="uq_trip_commute_state_trip"),)

    id = Column(String, primary_key=True)
    trip_id = Column(String, ForeignKey("trips.id", ondelete="CASCADE"), nullable=False)
    member_plans = Column(JSONB, nullable=False, default=dict)
    destination = Column(JSONB, nullable=True)
    routes = Column(JSONB, nullable=False, default=list)
    recommendation_id = Column(String, nullable=True)
    votes = Column(JSONB, nullable=False, default=dict)
    finalized_route_id = Column(String, nullable=True)
    updated_at = Column(DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now())
