import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_text.dart';
import '../../../../shared/widgets/back_button_tile.dart';
import '../../../../core/utils/geo_boundary.dart';
import '../../data/commute_models.dart';
import '../../data/commute_repository.dart';
import '../../data/routing_repository.dart';
import '../../data/commute_plan_repository.dart';

class CommutePlannerScreen extends ConsumerStatefulWidget {
  const CommutePlannerScreen({super.key, this.initialTrip});
  final Map<String, dynamic>? initialTrip;

  @override
  ConsumerState<CommutePlannerScreen> createState() =>
      _CommutePlannerScreenState();
}

class _CommutePlannerScreenState extends ConsumerState<CommutePlannerScreen> {
  late CommutePlace _origin = sampleCommutePlaces[1];
  late CommutePlace _destination = sampleCommutePlaces[0];
  List<CommuteRoute> _routes = [];
  bool _loading = false;
  String? _error;
  int _selected = 0;
  bool _saved = false;
  PassengerType _passenger = PassengerType.regular;
  TimeOfDay _target = const TimeOfDay(hour: 10, minute: 0);
  String? _savedRouteId;

  CommuteRoute? get _route => _routes.isEmpty ? null : _routes[_selected];

  @override
  void initState() {
    super.initState();
    final trip = widget.initialTrip;
    if (trip != null) {
      final name = trip['meetup']?.toString();
      final lat = (trip['latitude'] as num?)?.toDouble();
      final lng = (trip['longitude'] as num?)?.toDouble();
      if (name != null && lat != null && lng != null) {
        _destination = CommutePlace(name: name, point: LatLng(lat, lng));
      }
      final target = trip['arrivalTarget']?.toString();
      if (target != null) {
        final parsed = _parseTime(target);
        if (parsed != null) _target = parsed;
      }
    }
    _restoreAndLoad();
  }

  Future<void> _restoreAndLoad() async {
    final tripId = widget.initialTrip?['tripId']?.toString();
    var restored = false;
    if (tripId != null && tripId.isNotEmpty) {
      try {
        final plan = await ref
            .read(commutePlanRepositoryProvider)
            .getMyPlan(tripId)
            .timeout(const Duration(seconds: 5));
        if (plan != null && mounted) {
          restored = true;
          setState(() {
            _saved = plan['routeId'] != null;
            if (plan['origin'] is Map)
              _origin = CommutePlace.fromJson(
                Map<String, dynamic>.from(plan['origin'] as Map),
              );
            _savedRouteId = plan['routeId']?.toString();
            final target = plan['target']?.toString();
            if (target != null) _target = _parseTime(target) ?? _target;
            final passenger = plan['passenger']?.toString();
            for (final type in PassengerType.values) {
              if (type.name == passenger) _passenger = type;
            }
          });
        }
      } catch (_) {
        // Keep mock planning available while offline or before migration rollout.
      }
    }
    if (!restored && mounted) {
      try {
        final point = await ref
            .read(routingRepositoryProvider)
            .getCurrentLocation()
            .timeout(const Duration(seconds: 16));
        if (point != null &&
            GeoBoundary.isWithinMetroManila(point.latitude, point.longitude) &&
            mounted) {
          setState(
            () => _origin = CommutePlace(
              name: 'My current location',
              point: point,
            ),
          );
        }
      } catch (_) {
        // Keep the sample Manila origin available when location is denied or unavailable.
      }
    }
    if (mounted) _loadRoutes();
  }

  TimeOfDay? _parseTime(String value) {
    final m = RegExp(
      r'^(\d{1,2}):(\d{2})\s*(AM|PM)$',
      caseSensitive: false,
    ).firstMatch(value.trim());
    if (m == null) return null;
    var hour = int.parse(m.group(1)!);
    final minute = int.parse(m.group(2)!);
    if (hour == 12) hour = 0;
    if (m.group(3)!.toUpperCase() == 'PM') hour += 12;
    return TimeOfDay(hour: hour, minute: minute);
  }

  Future<void> _loadRoutes() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final routes = await ref
          .read(commuteRepositoryProvider)
          .findRoutes(_origin, _destination);
      if (!mounted) return;
      setState(() {
        _routes = routes;
        _selected = _savedRouteId == null
            ? 0
            : routes
                  .indexWhere((r) => r.id == _savedRouteId)
                  .clamp(0, routes.isEmpty ? 0 : routes.length - 1)
                  .toInt();
        _loading = false;
        if (routes.isEmpty)
          _error = 'No routes found. Try another origin or destination.';
      });
    } catch (_) {
      if (mounted)
        setState(() {
          _loading = false;
          _error = 'Could not load commute options. Please try again.';
        });
    }
  }

  Future<void> _choosePlace(bool chooseOrigin) async {
    if (!chooseOrigin && widget.initialTrip?.containsKey('tripId') == true)
      return;
    final selected = await showModalBottomSheet<CommutePlace>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _PlaceSearchSheet(),
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (chooseOrigin) {
        _origin = selected;
      } else {
        _destination = selected;
      }
      _saved = false;
    });
    _loadRoutes();
  }

  Future<void> _useCurrentLocation() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final point = await ref
          .read(routingRepositoryProvider)
          .getCurrentLocation();
      if (!mounted) return;
      if (point == null) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Location unavailable. Check GPS and location permission.',
            ),
          ),
        );
        return;
      }
      if (!GeoBoundary.isWithinMetroManila(point.latitude, point.longitude)) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'This prototype supports Metro Manila locations. Search for an origin within the service area.',
            ),
          ),
        );
        return;
      }
      setState(() {
        _origin = CommutePlace(name: 'My current location', point: point);
      });
      _loadRoutes();
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not access your location.')),
      );
    }
  }

  Future<void> _pickTarget() async {
    final chosen = await showTimePicker(
      context: context,
      initialTime: _target,
      helpText: 'Target arrival time',
    );
    if (chosen != null && mounted) {
      setState(() {
        _target = chosen;
        _saved = false;
      });
    }
  }

  DateTime get _targetDateTime {
    final now = DateTime.now();
    var target = DateTime(
      now.year,
      now.month,
      now.day,
      _target.hour,
      _target.minute,
    );
    if (target.isBefore(now)) target = target.add(const Duration(days: 1));
    return target;
  }

  String _money(double value) =>
      '₱${value.toStringAsFixed(value % 1 == 0 ? 0 : 2)}';
  Future<void> _saveOption() async {
    final route = _route;
    if (route == null) return;
    final prefs = await SharedPreferences.getInstance();
    final saved =
        prefs.getStringList('saved_individual_commutes') ?? <String>[];
    saved.add(
      jsonEncode({
        'origin': _origin.name,
        'destination': _destination.name,
        'route': route.name,
        'durationMinutes': route.totalMinutes,
        'target': _target.format(context),
        'passenger': _passenger.name,
        'fareLow': CommuteFareRules.estimate(route, _passenger).low,
        'fareHigh': CommuteFareRules.estimate(route, _passenger).high,
        'savedAt': DateTime.now().toIso8601String(),
      }),
    );
    await prefs.setStringList('saved_individual_commutes', saved);
    final tripId = widget.initialTrip?['tripId']?.toString();
    if (tripId != null && tripId.isNotEmpty) {
      try {
        await ref
            .read(commutePlanRepositoryProvider)
            .saveMyPlan(tripId, {
              'origin': _origin.toJson(),
              'destination': _destination.toJson(),
              'routeId': route.id,
              'route': route.toJson(),
              'durationMinutes': route.totalMinutes,
              'target': _target.format(context),
              'passenger': _passenger.name,
              'fareLow': CommuteFareRules.estimate(route, _passenger).low,
              'fareHigh': CommuteFareRules.estimate(route, _passenger).high,
            })
            .timeout(const Duration(seconds: 5));
        _savedRouteId = route.id;
      } catch (_) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Saved on this device. Trip sync is unavailable right now.',
              ),
            ),
          );
      }
    }
    if (mounted) setState(() => _saved = true);
  }

  String _fareText(CommuteRoute route) {
    final fare = CommuteFareRules.estimate(route, _passenger);
    return fare.low == fare.high
        ? _money(fare.low)
        : '${_money(fare.low)}–${_money(fare.high)}';
  }

  String _duration(int minutes) => minutes >= 60
      ? '${minutes ~/ 60} hr ${minutes % 60} min'
      : '$minutes min';

  @override
  Widget build(BuildContext context) {
    final route = _route;
    final middle = interpolate(_origin.point, _destination.point, .5);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 20, 10),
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
                            'Commute planner',
                            style: AppText.ui(
                              20,
                              FontWeight.w900,
                              color: AppColors.navy,
                            ),
                          ),
                          Text(
                            'Plan your trip to the meetup',
                            style: AppText.ui(
                              12,
                              FontWeight.w500,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Use current location',
                      onPressed: _useCurrentLocation,
                      icon: const Icon(
                        Icons.my_location_rounded,
                        color: AppColors.orange,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: _locationCard(),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    height: 210,
                    child: FlutterMap(
                      key: ValueKey('${_origin.point}-${_destination.point}'),
                      options: MapOptions(
                        initialCenter: middle,
                        initialZoom: 14,
                      ),
                      children: [
                        TileLayer(
                          urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                          userAgentPackageName: 'com.taralets.app',
                        ),
                        if (route != null)
                          PolylineLayer(
                            polylines: [
                              Polyline(
                                points: [
                                  _origin.point,
                                  interpolate(
                                    _origin.point,
                                    _destination.point,
                                    .45,
                                  ),
                                  _destination.point,
                                ],
                                color: AppColors.orange,
                                strokeWidth: 5,
                              ),
                            ],
                          ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: _origin.point,
                              width: 42,
                              height: 42,
                              child: const Icon(
                                Icons.trip_origin,
                                color: AppColors.navy,
                                size: 30,
                              ),
                            ),
                            Marker(
                              point: _destination.point,
                              width: 42,
                              height: 42,
                              child: const Icon(
                                Icons.location_on,
                                color: AppColors.orange,
                                size: 38,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 13, 18, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Route options',
                            style: AppText.ui(
                              17,
                              FontWeight.w900,
                              color: AppColors.navy,
                            ),
                          ),
                        ),
                        if (!_loading && route != null)
                          Text(
                            '${_routes.length} options',
                            style: AppText.ui(
                              12,
                              FontWeight.w700,
                              color: AppColors.muted,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Prototype results · route paths, stops, and travel times are simulated.',
                      style: AppText.ui(
                        10,
                        FontWeight.w500,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_loading)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(30),
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.orange),
                  ),
                ),
              )
            else if (_error != null)
              SliverToBoxAdapter(child: _emptyState())
            else
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 118,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    scrollDirection: Axis.horizontal,
                    itemCount: _routes.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, index) =>
                        _routeCard(_routes[index], index),
                  ),
                ),
              ),
            if (route != null) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 20, 18, 8),
                  child: Text(
                    'Directions',
                    style: AppText.ui(
                      17,
                      FontWeight.w900,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(child: _directions(route)),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 20, 18, 8),
                  child: Text(
                    'Fare estimate',
                    style: AppText.ui(
                      17,
                      FontWeight.w900,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(child: _fareCard(route)),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 20, 18, 8),
                  child: Text(
                    'Your departure plan',
                    style: AppText.ui(
                      17,
                      FontWeight.w900,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(child: _individualDepartureCard(route)),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                  child: Column(
                    children: [
                      OutlinedButton.icon(
                        onPressed: _saveOption,
                        icon: Icon(
                          _saved
                              ? Icons.bookmark_added
                              : Icons.bookmark_add_outlined,
                        ),
                        label: Text(
                          _saved
                              ? 'Commute option saved'
                              : 'Save this commute option',
                        ),
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: () => context.push(
                          '/group-commute-planner',
                          extra: {
                            'meetup': _destination.name,
                            'latitude': _destination.point.latitude,
                            'longitude': _destination.point.longitude,
                            'tripId': widget.initialTrip?['tripId'],
                            'isLeader': widget.initialTrip?['isLeader'],
                            'memberCount': widget.initialTrip?['memberCount'],
                            'stops':
                                widget.initialTrip?['stops'] ??
                                [
                                  {
                                    'name': _destination.name,
                                    'latitude': _destination.point.latitude,
                                    'longitude': _destination.point.longitude,
                                  },
                                ],
                          },
                        ),
                        icon: const Icon(Icons.groups_rounded),
                        label: const Text('Continue to group travel'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 28)),
          ],
        ),
      ),
    );
  }

  Widget _locationCard() => Container(
    padding: const EdgeInsets.symmetric(vertical: 7),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      children: [
        _placeRow(
          'From',
          _origin.name,
          Icons.trip_origin,
          AppColors.navy,
          () => _choosePlace(true),
        ),
        const Divider(height: 1, indent: 54, endIndent: 14),
        _placeRow(
          'To',
          _destination.name,
          Icons.location_on,
          AppColors.orange,
          () => _choosePlace(false),
          editable: widget.initialTrip?.containsKey('tripId') != true,
        ),
      ],
    ),
  );

  Widget _placeRow(
    String label,
    String value,
    IconData icon,
    Color color,
    VoidCallback onTap, {
    bool editable = true,
  }) => ListTile(
    dense: true,
    onTap: onTap,
    leading: Icon(icon, color: color),
    title: Text(
      label.toUpperCase(),
      style: AppText.ui(
        9,
        FontWeight.w800,
        color: AppColors.muted,
        letterSpacing: .8,
      ),
    ),
    subtitle: Text(
      value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppText.ui(13, FontWeight.w700, color: AppColors.text),
    ),
    trailing: editable
        ? const Icon(
            Icons.edit_location_alt_outlined,
            size: 19,
            color: AppColors.muted,
          )
        : const Icon(Icons.lock_outline, size: 17, color: AppColors.muted),
  );

  Widget _routeCard(CommuteRoute route, int index) {
    final chosen = index == _selected;
    return InkWell(
      onTap: () => setState(() {
        _selected = index;
        _saved = false;
      }),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 205,
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: chosen ? AppColors.navy : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: chosen ? AppColors.navy : AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  index == 0 ? Icons.alt_route : Icons.directions_transit,
                  color: chosen ? Colors.white : AppColors.orange,
                  size: 18,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    route.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.ui(
                      12,
                      FontWeight.w800,
                      color: chosen ? Colors.white : AppColors.navy,
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              _duration(route.totalMinutes),
              style: AppText.ui(
                18,
                FontWeight.w900,
                color: chosen ? Colors.white : AppColors.text,
              ),
            ),
            Text(
              '${_fareText(route)} · ${route.transfers} transfers',
              style: AppText.ui(
                11,
                FontWeight.w600,
                color: chosen ? Colors.white70 : AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _directions(CommuteRoute route) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 18),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      children: [
        for (var i = 0; i < route.legs.length; i++)
          _legRow(route.legs[i], i, route.legs.length),
      ],
    ),
  );

  Widget _legRow(TransitLeg leg, int index, int total) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 30,
        child: Column(
          children: [
            Icon(
              leg.isWalk ? Icons.directions_walk : Icons.directions_transit,
              size: 19,
              color: leg.isWalk ? AppColors.muted : AppColors.orange,
            ),
            if (index < total - 1)
              Container(width: 2, height: 38, color: AppColors.border),
          ],
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                leg.isWalk ? leg.line : '${leg.mode} · ${leg.line}',
                style: AppText.ui(12, FontWeight.w800, color: AppColors.navy),
              ),
              Text(
                '${leg.from} → ${leg.to}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.ui(11, FontWeight.w500, color: AppColors.muted),
              ),
              Text(
                '${leg.minutes} min${leg.isWalk ? '' : ' · ${leg.distanceKm.toStringAsFixed(1)} km'}',
                style: AppText.ui(10, FontWeight.w700, color: AppColors.text),
              ),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _fareCard(CommuteRoute route) {
    final estimate = CommuteFareRules.estimate(route, _passenger);
    final rideLegs = route.legs.where((leg) => !leg.isWalk).toList();
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_money(estimate.low)}–${_money(estimate.high)}',
                  style: AppText.ui(23, FontWeight.w900, color: AppColors.navy),
                ),
              ),
              DropdownButton<PassengerType>(
                value: _passenger,
                underline: const SizedBox(),
                isDense: true,
                items: PassengerType.values
                    .map(
                      (p) => DropdownMenuItem(
                        value: p,
                        child: Text(
                          p.label,
                          style: AppText.ui(
                            11,
                            FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _passenger = value;
                      _saved = false;
                    });
                  }
                },
              ),
            ],
          ),
          Text(
            _passenger.hasDiscount
                ? '20% passenger discount applied per eligible ride.'
                : 'Estimated fare per person · walking is free.',
            style: AppText.ui(11, FontWeight.w500, color: AppColors.muted),
          ),
          const Divider(height: 18),
          for (var i = 0; i < rideLegs.length; i++) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${i + 1}. ${rideLegs[i].mode} · ${rideLegs[i].line}',
                    style: AppText.ui(
                      11,
                      FontWeight.w600,
                      color: AppColors.text,
                    ),
                  ),
                ),
                Text(
                  _fareText(
                    CommuteRoute(
                      id: route.id,
                      name: route.name,
                      legs: [rideLegs[i]],
                      transitDistanceKm: rideLegs[i].distanceKm,
                      totalMinutes: rideLegs[i].minutes,
                      transfers: 0,
                    ),
                  ),
                  style: AppText.ui(11, FontWeight.w800, color: AppColors.navy),
                ),
              ],
            ),
          ],
          const Divider(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Total per person',
                  style: AppText.ui(12, FontWeight.w800, color: AppColors.navy),
                ),
              ),
              Text(
                '${_money(estimate.low)}–${_money(estimate.high)}',
                style: AppText.ui(14, FontWeight.w900, color: AppColors.navy),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Formula: base fare + rate × succeeding km (rounded to ₱0.25). Fare reference: ${CommuteFareRules.effectivity}. Estimates may differ from fares charged.',
            style: AppText.ui(
              10,
              FontWeight.w400,
              color: AppColors.muted,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _individualDepartureCard(CommuteRoute route) {
    final target = _targetDateTime;
    final leave = target.subtract(Duration(minutes: route.totalMinutes));
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(
                Icons.event_available,
                color: AppColors.orange,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Arrive by ${_target.format(context)}',
                  style: AppText.ui(13, FontWeight.w800, color: AppColors.navy),
                ),
              ),
              TextButton(onPressed: _pickTarget, child: const Text('Change')),
            ],
          ),
          const Divider(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(
              Icons.person_pin_circle_outlined,
              color: AppColors.orange,
            ),
            title: Text(
              'Your estimated journey · ${_duration(route.totalMinutes)}',
              style: AppText.ui(12, FontWeight.w700, color: AppColors.text),
            ),
            subtitle: Text(
              'From ${_origin.name} to ${_destination.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.ui(10, FontWeight.w500, color: AppColors.muted),
            ),
            trailing: Text(
              TimeOfDay.fromDateTime(leave).format(context),
              style: AppText.ui(13, FontWeight.w900, color: AppColors.navy),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'This is your personal departure time. Each member plans from their own origin.',
              style: AppText.ui(10, FontWeight.w400, color: AppColors.muted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState() => Padding(
    padding: const EdgeInsets.all(22),
    child: Center(
      child: Column(
        children: [
          const Icon(Icons.route_outlined, size: 34, color: AppColors.muted),
          const SizedBox(height: 8),
          Text(
            _error ?? '',
            textAlign: TextAlign.center,
            style: AppText.ui(12, FontWeight.w600, color: AppColors.muted),
          ),
          TextButton(onPressed: _loadRoutes, child: const Text('Try again')),
        ],
      ),
    ),
  );
}

class _PlaceSearchSheet extends ConsumerStatefulWidget {
  @override
  ConsumerState<_PlaceSearchSheet> createState() => _PlaceSearchSheetState();
}

class _PlaceSearchSheetState extends ConsumerState<_PlaceSearchSheet> {
  final _controller = TextEditingController();
  List<CommutePlace> _results = sampleCommutePlaces;
  bool _loading = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search(String query) async {
    final value = query.trim();
    if (value.length < 2) {
      setState(() {
        _results = sampleCommutePlaces;
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    final local = sampleCommutePlaces
        .where((p) => p.name.toLowerCase().contains(value.toLowerCase()))
        .toList();
    final remote = await ref
        .read(routingRepositoryProvider)
        .searchPlaces(value);
    if (!mounted) return;
    final places = remote
        .map(
          (item) => CommutePlace(
            name: item['name'].toString(),
            point: LatLng(
              (item['lat'] as num).toDouble(),
              (item['lng'] as num).toDouble(),
            ),
          ),
        )
        .toList();
    setState(() {
      _results = [
        ...places,
        ...local.where((p) => !places.any((e) => e.name == p.name)),
      ];
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        height: MediaQuery.sizeOf(context).height * .72,
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
        decoration: const BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _controller,
              autofocus: true,
              onChanged: _search,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search a Manila location',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.orange),
                    )
                  : _results.isEmpty
                  ? const Center(
                      child: Text('No matching places. Try another search.'),
                    )
                  : ListView.builder(
                      itemCount: _results.length,
                      itemBuilder: (context, index) {
                        final place = _results[index];
                        return Card(
                          color: Colors.white,
                          child: ListTile(
                            leading: const Icon(
                              Icons.place_outlined,
                              color: AppColors.orange,
                            ),
                            title: Text(place.name),
                            subtitle: const Text(
                              'Manila · prototype route coverage',
                            ),
                            onTap: () => Navigator.pop(context, place),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}
