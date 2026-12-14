import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import 'commute_models.dart';

abstract interface class CommuteRepository {
  Future<List<CommuteRoute>> findRoutes(CommutePlace origin, CommutePlace destination);
}

/// Deterministic Manila prototype source. Replace this implementation with an
/// API repository while retaining the same route models consumed by the UI.
class MockCommuteRepository implements CommuteRepository {
  static const _distance = Distance();

  @override
  Future<List<CommuteRoute>> findRoutes(
    CommutePlace origin,
    CommutePlace destination,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 450));
    final km = _distance.as(LengthUnit.Kilometer, origin.point, destination.point);
    if (km < 0.15) return const [];
    final scale = (km / 3.2).clamp(0.65, 2.4).toDouble();
    final hash = (origin.name.hashCode ^ destination.name.hashCode).abs();
    final routes = <CommuteRoute>[
      _route(
        id: 'direct', name: 'Fewer transfers',
        minutes: (17 + km * 8 + hash % 5).round(), transfers: 0,
        transitKm: km * 1.05, walkIn: 0.45 + hash % 3 * 0.1, walkOut: 0.35,
        firstMode: 'Traditional jeepney', firstLine: 'City jeepney',
        origin: origin, destination: destination, scale: scale,
      ),
      _route(
        id: 'balanced', name: 'Balanced journey',
        minutes: (20 + km * 7 + hash % 7).round(), transfers: 1,
        transitKm: km * 1.12, walkIn: 0.3, walkOut: 0.25,
        firstMode: 'Modern jeepney', firstLine: 'Modern PUJ',
        origin: origin, destination: destination, scale: scale,
        secondMode: 'City bus', secondLine: 'City bus connection',
      ),
      _route(
        id: 'walk', name: 'Less walking',
        minutes: (25 + km * 6 + hash % 4).round(), transfers: 1,
        transitKm: km * 1.18, walkIn: 0.15, walkOut: 0.15,
        firstMode: 'City bus', firstLine: 'Ordinary city bus',
        origin: origin, destination: destination, scale: scale,
        secondMode: 'Traditional jeepney', secondLine: 'Local jeepney',
      ),
    ];
    return routes;
  }

  CommuteRoute _route({
    required String id,
    required String name,
    required int minutes,
    required int transfers,
    required double transitKm,
    required double walkIn,
    required double walkOut,
    required String firstMode,
    required String firstLine,
    required CommutePlace origin,
    required CommutePlace destination,
    required double scale,
    String? secondMode,
    String? secondLine,
  }) {
    final legs = <TransitLeg>[
      TransitLeg(mode: 'Walk', line: 'Walk to stop', from: origin.name,
        to: 'Nearby transit stop', distanceKm: walkIn, minutes: (walkIn * 13).ceil()),
      TransitLeg(mode: firstMode, line: firstLine, from: 'Nearby transit stop',
        to: secondMode == null ? 'Stop near ${destination.name}' : 'Transfer point',
        distanceKm: secondMode == null ? transitKm : transitKm * 0.56,
        minutes: (minutes * (secondMode == null ? 0.72 : 0.43)).round()),
    ];
    if (secondMode != null) {
      legs.addAll([
        TransitLeg(mode: 'Walk', line: 'Transfer walk', from: 'Transfer point',
          to: 'Connecting stop', distanceKm: 0.18 * scale, minutes: 3),
        TransitLeg(mode: secondMode, line: secondLine!, from: 'Connecting stop',
          to: 'Stop near ${destination.name}', distanceKm: transitKm * 0.44,
          minutes: (minutes * 0.31).round()),
      ]);
    }
    legs.add(TransitLeg(mode: 'Walk', line: 'Walk to destination',
      from: 'Stop near ${destination.name}', to: destination.name,
      distanceKm: walkOut, minutes: (walkOut * 13).ceil()));
    return CommuteRoute(id: id, name: name, legs: legs,
      transitDistanceKm: transitKm, totalMinutes: minutes, transfers: transfers);
  }
}

final commuteRepositoryProvider = Provider<CommuteRepository>(
  (ref) => MockCommuteRepository(),
);

double manilaDistanceKm(LatLng a, LatLng b) =>
    const Distance().as(LengthUnit.Kilometer, a, b);

const sampleCommutePlaces = <CommutePlace>[
  CommutePlace(name: 'Plaza Roma, Intramuros', point: LatLng(14.5896, 120.9753)),
  CommutePlace(name: 'Rizal Park', point: LatLng(14.5831, 120.9794)),
  CommutePlace(name: 'Binondo Church', point: LatLng(14.6004, 120.9742)),
  CommutePlace(name: 'National Museum', point: LatLng(14.5870, 120.9815)),
  CommutePlace(name: 'Manila City Hall', point: LatLng(14.5905, 120.9810)),
  CommutePlace(name: 'Tutuban Center', point: LatLng(14.6098, 120.9746)),
  CommutePlace(name: 'University of Santo Tomas', point: LatLng(14.6091, 120.9890)),
  CommutePlace(name: 'Paco Park', point: LatLng(14.5794, 120.9912)),
];

List<MemberDeparture> sampleMemberDepartures(LatLng destination, {int baseDuration = 30}) {
  const origins = [
    ('Ana', 'Tondo', LatLng(14.617, 120.967)),
    ('Paola', 'Sampaloc', LatLng(14.610, 120.994)),
    ('Jewelle', 'Ermita', LatLng(14.575, 120.985)),
  ];
  return origins.map((entry) {
    final km = manilaDistanceKm(entry.$3, destination);
    return MemberDeparture(name: entry.$1, origin: entry.$2,
      durationMinutes: (baseDuration + km * 2).round());
  }).toList();
}

LatLng interpolate(LatLng a, LatLng b, double amount) => LatLng(
  a.latitude + (b.latitude - a.latitude) * amount,
  a.longitude + (b.longitude - a.longitude) * amount,
);
