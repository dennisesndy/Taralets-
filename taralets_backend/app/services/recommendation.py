from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.poi import Place

from app.services.itinerary.group_scoring import (
    aggregate_group_scores,
    _canonical_activity,
    place_matches_activity_preferences,
)


def rank_group_activities(group_profiles: list[dict]) -> list[str]:
    """Rank group activities by number of members who selected each one."""
    support: dict[str, int] = {}
    first_seen: dict[str, int] = {}
    sequence = 0
    for member in group_profiles:
        member_tags = []
        seen = set()
        for tag in member.get("activity_tags") or []:
            activity = _canonical_activity(tag)
            if activity and activity not in seen:
                seen.add(activity)
                member_tags.append(activity)
        for activity in member_tags:
            first_seen.setdefault(activity, sequence)
            support[activity] = support.get(activity, 0) + 1
            sequence += 1
    return sorted(
        support,
        key=lambda activity: (-support[activity], first_seen[activity]),
    )


def filter_by_group_activities(places, group_profiles):
    selected_activities = [
        tag
        for member in group_profiles
        for tag in (member.get("activity_tags") or [])
    ]
    if not selected_activities:
        return list(places)
    return [
        place for place in places
        if place_matches_activity_preferences(place, selected_activities)
    ]


async def get_group_recommendations(
    db: AsyncSession,
    group_profiles: list[dict],
    origin_lat: float | None = None,
    origin_lon: float | None = None,
    max_radius: int = 3000,
    limit: int = 30,
    offset: int = 0,
):

    if not group_profiles:
        return []

    # ---------------------------------------------------------
    # 1. Load all places
    # ---------------------------------------------------------

    result = await db.execute(
        select(Place)
    )

    all_places = result.scalars().all()

    if not all_places:
        return []

    # ---------------------------------------------------------
    # 2. Filter by selected group activities
    # ---------------------------------------------------------

    candidates = filter_by_group_activities(all_places, group_profiles)

    if not candidates:
        return []

    from app.services.itinerary.group_scoring import accessibility_match_status
    with_accessibility_needs = any(
        member.get("accessibility_preferences")
        for member in group_profiles
    )
    if with_accessibility_needs:
        candidates = [
            place for place in candidates
            if accessibility_match_status(place, group_profiles) != "does_not_meet"
        ]
    # ---------------------------------------------------------
    # 3. Group consensus scoring
    # ---------------------------------------------------------

    recommendations = aggregate_group_scores(
        group_profiles=group_profiles,
        candidate_places=candidates,
        origin_lat=origin_lat,
        origin_lon=origin_lon,
        max_radius=max_radius,
    )

    return recommendations[offset : offset + limit]
