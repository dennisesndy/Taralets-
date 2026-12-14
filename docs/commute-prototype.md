# Commute planner prototype

The mobile commute planner is reachable from an active trip through **Plan my commute**. It uses `CommuteRepository` and its `MockCommuteRepository` implementation to generate deterministic Manila route alternatives from the selected coordinates. `CommuteRoute` and `TransitLeg` keep walking and transit steps separate so an API-backed repository can return the same UI contract later.

The location search reuses `RoutingRepository.searchPlaces` and its current-location permission flow. Search fallbacks and group member origins are sample Manila locations. Route paths, transfer stops, and travel times are simulated; they are not live Google Maps directions or transit schedules.

Fare inputs are maintained separately in `commute_fare_reference.dart`. The prototype reference rows reflect the fare guide announced effective 28 September 2026 for traditional PUJ, modern PUJ, and ordinary city bus ([PTV News report](https://ptvnews.ph/ltfrb-releases-new-matrices-for-puv-fare-hikes-effective-sept-28/)). Fare estimation follows the study's per-segment base fare plus succeeding-kilometre rule, applies the published student/senior/PWD rates, excludes walking, and presents a range from the mock segment-distance interval. Verify and refresh the versioned table against the active LTFRB guide before operational use. Rail fares are not included in the current mock alternatives.

Target-arrival changes recalculate member departure times from each sample member's travel duration. Selecting another route updates the directions, per-person and group fare totals, and member durations. Member names/origins and the route feed remain prototype data pending member-origin persistence and a routing API integration.
