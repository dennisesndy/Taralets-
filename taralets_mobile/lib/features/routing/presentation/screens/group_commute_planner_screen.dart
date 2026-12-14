import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text.dart';
import '../../../../shared/widgets/back_button_tile.dart';
import '../../data/commute_models.dart';
import '../../data/commute_repository.dart';
import '../../data/commute_plan_repository.dart';
import '../../../../repositories/repository_providers.dart';

/// Shared post-meetup journey. Kept separate from each member's commute to
/// the meeting point; its origin is the group's common meeting location.
class GroupCommutePlannerScreen extends ConsumerStatefulWidget {
  const GroupCommutePlannerScreen({super.key, required this.trip});
  final Map<String, dynamic> trip;

  @override
  ConsumerState<GroupCommutePlannerScreen> createState() =>
      _GroupCommutePlannerScreenState();
}

class _GroupCommutePlannerScreenState
    extends ConsumerState<GroupCommutePlannerScreen> {
  late final CommutePlace _origin = CommutePlace(
    name: widget.trip['meetup']?.toString() ?? 'Meeting point',
    point: LatLng(
      (widget.trip['latitude'] as num?)?.toDouble() ?? 14.5896,
      (widget.trip['longitude'] as num?)?.toDouble() ?? 120.9753,
    ),
  );
  CommutePlace _destination = sampleCommutePlaces.last;
  List<CommuteRoute> _routes = [];
  Map<String, String> _votes = {};
  String? _finalized;
  String? _myVote;
  bool _loading = false;
  String? _error;
  bool _sharedSync = false;
  bool _forcePublish = false;
  String _voterName = 'You';
  Timer? _refreshTimer;

  int _fare(CommuteRoute route) =>
      CommuteFareRules.estimate(route, PassengerType.regular).low.round();
  CommuteRoute? get _recommended {
    if (_routes.isEmpty) return null;
    final fastest = _routes
        .map((route) => route.totalMinutes)
        .reduce((a, b) => a < b ? a : b);
    final practical = _routes
        .where((route) => route.totalMinutes <= fastest * 1.25)
        .toList();
    practical.sort((a, b) => _fare(a).compareTo(_fare(b)));
    return practical.first;
  }

  @override
  void initState() {
    super.initState();
    _load();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 6),
      (_) => _refreshSharedState(),
    );
    Future.microtask(() async {
      try {
        final user = await ref.read(currentUserProvider.future);
        if (mounted)
          setState(
            () => _voterName = user.fullName.isEmpty
                ? user.username
                : user.fullName,
          );
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _finalized = null;
      _votes.clear();
    });
    try {
      final routes = await ref
          .read(commuteRepositoryProvider)
          .findRoutes(_origin, _destination);
      if (!mounted) return;
      final tripId = widget.trip['tripId']?.toString();
      if (tripId != null && tripId.isNotEmpty) {
        try {
          final saved = await ref
              .read(commutePlanRepositoryProvider)
              .getGroupPlan(tripId)
              .timeout(const Duration(seconds: 5));
          final savedRoutes = (saved['routes'] as List? ?? const [])
              .whereType<Map>()
              .map(
                (row) => CommuteRoute.fromJson(Map<String, dynamic>.from(row)),
              )
              .toList();
          if (savedRoutes.isNotEmpty && !_forcePublish) {
            final destination = saved['destination'];
            setState(() {
              _routes = savedRoutes;
              if (destination is Map)
                _destination = CommutePlace.fromJson(
                  Map<String, dynamic>.from(destination),
                );
              _votes = Map<String, String>.from(
                (saved['votes'] as Map? ?? const {}).map(
                  (k, v) => MapEntry(k.toString(), v.toString()),
                ),
              );
              _finalized = saved['finalized_route_id']?.toString();
              _myVote = saved['my_vote']?.toString();
              _sharedSync = true;
              _loading = false;
            });
            return;
          }
          if (routes.isNotEmpty) {
            final recommendation = _recommendFor(routes);
            final shared = await ref
                .read(commutePlanRepositoryProvider)
                .saveGroupPlan(tripId, {
                  'destination': _destination.toJson(),
                  'routes': routes.map((r) => r.toJson()).toList(),
                  'recommendation_id': recommendation?.id ?? routes.first.id,
                })
                .timeout(const Duration(seconds: 5));
            setState(() {
              _routes = routes;
              _votes = {};
              _finalized = null;
              _sharedSync = true;
              _loading = false;
              _applyGroupPayload(shared);
              _forcePublish = false;
            });
            return;
          }
        } catch (_) {
          // Keep route planning available when the commute API is offline.
        }
      }
      setState(() {
        _routes = routes;
        _loading = false;
        _sharedSync = false;
        if (routes.isEmpty) _error = 'No routes found for this destination.';
      });
    } catch (_) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = 'Could not load shared routes. Try again.';
        });
    }
  }

  Future<void> _chooseDestination() async {
    final place = await showModalBottomSheet<CommutePlace>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          shrinkWrap: true,
          children: [
            for (final item in sampleCommutePlaces.where(
              (p) => p.name != _origin.name,
            ))
              ListTile(
                leading: const Icon(
                  Icons.place_outlined,
                  color: AppColors.orange,
                ),
                title: Text(item.name),
                onTap: () => Navigator.pop(context, item),
              ),
          ],
        ),
      ),
    );
    if (place != null && mounted) {
      setState(() {
        _destination = place;
        _forcePublish = true;
      });
      _load();
    }
  }

  int get _leadingVotes =>
      _votes.values.where((id) => id == _groupPreferred?.id).length;
  CommuteRoute? get _groupPreferred {
    if (_votes.isEmpty || _routes.isEmpty) return null;
    final counts = <String, int>{};
    for (final route in _votes.values) {
      counts.update(route, (count) => count + 1, ifAbsent: () => 1);
    }
    final maxVotes = counts.values.reduce((a, b) => a > b ? a : b);
    final winners = counts.entries
        .where((e) => e.value == maxVotes)
        .map((e) => e.key)
        .toSet();
    if (winners.contains(_recommended?.id)) return _recommended;
    return _routes.where((route) => winners.contains(route.id)).first;
  }

  CommuteRoute? _recommendFor(List<CommuteRoute> routes) {
    if (routes.isEmpty) return null;
    final fastest = routes
        .map((r) => r.totalMinutes)
        .reduce((a, b) => a < b ? a : b);
    final practical =
        routes.where((r) => r.totalMinutes <= fastest * 1.25).toList()
          ..sort((a, b) => _fare(a).compareTo(_fare(b)));
    return practical.first;
  }

  void _applyGroupPayload(Map<String, dynamic> payload) {
    final sharedRoutes = (payload['routes'] as List? ?? const [])
        .whereType<Map>()
        .map((row) => CommuteRoute.fromJson(Map<String, dynamic>.from(row)))
        .toList();
    if (sharedRoutes.isNotEmpty) _routes = sharedRoutes;
    final destination = payload['destination'];
    if (destination is Map)
      _destination = CommutePlace.fromJson(
        Map<String, dynamic>.from(destination),
      );
    _votes = Map<String, String>.from(
      (payload['votes'] as Map? ?? const {}).map(
        (k, v) => MapEntry(k.toString(), v.toString()),
      ),
    );
    _finalized = payload['finalized_route_id']?.toString();
    _myVote = payload['my_vote']?.toString();
  }

  Future<void> _refreshSharedState() async {
    final tripId = widget.trip['tripId']?.toString();
    if (tripId == null || tripId.isEmpty || !_sharedSync || !mounted) return;
    try {
      final payload = await ref
          .read(commutePlanRepositoryProvider)
          .getGroupPlan(tripId)
          .timeout(const Duration(seconds: 5));
      if (mounted) setState(() => _applyGroupPayload(payload));
    } catch (_) {}
  }

  Future<void> _castVote(String routeId) async {
    final tripId = widget.trip['tripId']?.toString();
    try {
      if (tripId != null && tripId.isNotEmpty && _sharedSync) {
        final payload = await ref
            .read(commutePlanRepositoryProvider)
            .vote(tripId, routeId)
            .timeout(const Duration(seconds: 5));
        if (mounted) setState(() => _applyGroupPayload(payload));
        return;
      }
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save your vote: $error')),
        );
      return;
    }
    setState(() => _votes['local-user'] = routeId);
  }

  Future<void> _finalizeRoute() async {
    final tripId = widget.trip['tripId']?.toString();
    if (tripId != null && tripId.isNotEmpty && _sharedSync) {
      try {
        final payload = await ref
            .read(commutePlanRepositoryProvider)
            .finalize(tripId)
            .timeout(const Duration(seconds: 5));
        if (mounted) setState(() => _applyGroupPayload(payload));
      } catch (error) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not finalize route: $error')),
          );
      }
      return;
    }
    if (_groupPreferred != null)
      setState(() => _finalized = _groupPreferred!.id);
  }

  @override
  Widget build(BuildContext context) {
    final recommendation = _recommended;
    final preferred = _groupPreferred;
    final requiredVotes = _sharedSync
        ? (widget.trip['memberCount'] as num?)?.toInt() ?? 1
        : 1;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 20, 14),
                child: Row(
                  children: [
                    BackButtonTile(
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Group commute',
                            style: AppText.ui(
                              20,
                              FontWeight.w900,
                              color: AppColors.navy,
                            ),
                          ),
                          Text(
                            'Plan the shared journey after meeting',
                            style: AppText.ui(
                              12,
                              FontWeight.w500,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.group, color: AppColors.navy),
                        title: const Text('Shared origin'),
                        subtitle: Text(_origin.name),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        onTap: _chooseDestination,
                        leading: const Icon(
                          Icons.flag,
                          color: AppColors.orange,
                        ),
                        title: const Text('Next destination'),
                        subtitle: Text(_destination.name),
                        trailing: const Icon(Icons.edit_location_alt_outlined),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
                child: Text(
                  'Available routes',
                  style: AppText.ui(17, FontWeight.w900, color: AppColors.navy),
                ),
              ),
            ),
            if (_loading)
              const SliverToBoxAdapter(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(color: AppColors.orange),
                  ),
                ),
              )
            else if (_error != null)
              SliverToBoxAdapter(
                child: Center(
                  child: Column(
                    children: [
                      Text(_error!),
                      TextButton(
                        onPressed: _load,
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
              )
            else
              SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final route = _routes[index];
                  final isApp = route.id == recommendation?.id;
                  final isPreferred = route.id == preferred?.id;
                  final count = _votes.values
                      .where((id) => id == route.id)
                      .length;
                  return Card(
                    margin: const EdgeInsets.fromLTRB(18, 4, 18, 8),
                    color: Colors.white,
                    child: Padding(
                      padding: const EdgeInsets.all(13),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  route.name,
                                  style: AppText.ui(
                                    14,
                                    FontWeight.w800,
                                    color: AppColors.navy,
                                  ),
                                ),
                              ),
                              if (isApp)
                                const _Tag(
                                  'APP PICK',
                                  AppColors.blueSoft,
                                  AppColors.navy,
                                ),
                              if (isPreferred)
                                const _Tag(
                                  'GROUP PICK',
                                  AppColors.greenSoft,
                                  AppColors.greenText,
                                ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${route.totalMinutes} min · ${route.transfers} transfers · ₱${_fare(route)}+ per person',
                            style: AppText.ui(
                              12,
                              FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Text(
                                '$count vote${count == 1 ? '' : 's'}',
                                style: AppText.ui(
                                  11,
                                  FontWeight.w700,
                                  color: AppColors.text,
                                ),
                              ),
                              const Spacer(),
                              TextButton(
                                onPressed: _finalized == null
                                    ? () => _castVote(route.id)
                                    : null,
                                child: Text(
                                  _myVote == route.id ? 'Your vote' : 'Vote',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }, childCount: _routes.length),
              ),
            if (_routes.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Voting as $_voterName',
                        style: AppText.ui(
                          11,
                          FontWeight.w600,
                          color: AppColors.muted,
                        ),
                      ),
                      Text(
                        preferred == null
                            ? 'Group preference: waiting for votes'
                            : 'Group preference: ${preferred.name} (${_leadingVotes} votes)',
                        style: AppText.ui(
                          12,
                          FontWeight.w800,
                          color: AppColors.greenText,
                        ),
                      ),
                      Text(
                        _sharedSync
                            ? '${_votes.length} of $requiredVotes member votes · shared with the trip'
                            : 'Offline demo votes are not shared and reset when you leave this screen.',
                        style: AppText.ui(
                          10,
                          FontWeight.w500,
                          color: AppColors.muted,
                        ),
                      ),
                      if (preferred != null && _votes.length < requiredVotes)
                        Text(
                          'Waiting for ${requiredVotes - _votes.length} member vote(s) before finalization.',
                          style: AppText.ui(
                            10,
                            FontWeight.w500,
                            color: AppColors.muted,
                          ),
                        ),
                      const SizedBox(height: 8),
                      if (widget.trip['isLeader'] == true)
                        FilledButton(
                          onPressed:
                              preferred == null ||
                                  _finalized != null ||
                                  _votes.length < requiredVotes
                              ? null
                              : _finalizeRoute,
                          child: Text(
                            _finalized == null
                                ? 'Finalize group-preferred route'
                                : 'Finalized: ${_routes.firstWhere((r) => r.id == _finalized).name}',
                          ),
                        ),
                      if (_finalized != null &&
                          _routes.any((r) => r.id == _finalized))
                        _finalizedDetails(
                          _routes.firstWhere((r) => r.id == _finalized),
                        ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _finalizedDetails(CommuteRoute route) {
    final fare = CommuteFareRules.estimate(route, PassengerType.regular);
    final memberCount = (widget.trip['memberCount'] as num?)?.toInt() ?? 1;
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Finalized group journey · ${route.name}',
              style: AppText.ui(14, FontWeight.w900, color: AppColors.navy),
            ),
            Text(
              '${route.totalMinutes} min · ${route.transfers} transfers',
              style: AppText.ui(12, FontWeight.w600, color: AppColors.muted),
            ),
            Text(
              'Fare per person: ₱${fare.low.toStringAsFixed(0)}–₱${fare.high.toStringAsFixed(0)} · estimated group total for $memberCount: ₱${(fare.low * memberCount).toStringAsFixed(0)}–₱${(fare.high * memberCount).toStringAsFixed(0)}',
              style: AppText.ui(11, FontWeight.w700, color: AppColors.navy),
            ),
            const Divider(),
            for (final leg in route.legs)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text(
                  '${leg.isWalk ? 'Walk' : '${leg.mode} · ${leg.line}'}: ${leg.from} → ${leg.to} · ${leg.minutes} min',
                  style: AppText.ui(11, FontWeight.w500, color: AppColors.text),
                ),
              ),
            Text(
              'Estimated fares may differ from actual fares.',
              style: AppText.ui(10, FontWeight.w500, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label, this.background, this.foreground);
  final String label;
  final Color background;
  final Color foreground;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(left: 5),
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      label,
      style: AppText.ui(8, FontWeight.w800, color: foreground),
    ),
  );
}
