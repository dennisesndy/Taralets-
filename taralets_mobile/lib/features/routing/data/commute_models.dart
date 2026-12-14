import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'commute_fare_reference.dart';

enum PassengerType { regular, student, senior, pwd }

extension PassengerTypeLabel on PassengerType {
  String get label => switch (this) {
    PassengerType.regular => 'Regular',
    PassengerType.student => 'Student',
    PassengerType.senior => 'Senior citizen',
    PassengerType.pwd => 'Person with disability',
  };

  bool get hasDiscount => this != PassengerType.regular;
}

class CommutePlace {
  const CommutePlace({required this.name, required this.point});
  final String name;
  final LatLng point;

  Map<String, dynamic> toJson() => {
    'name': name,
    'latitude': point.latitude,
    'longitude': point.longitude,
  };

  factory CommutePlace.fromJson(Map<String, dynamic> json) => CommutePlace(
    name: json['name']?.toString() ?? 'Selected location',
    point: LatLng(
      (json['latitude'] as num).toDouble(),
      (json['longitude'] as num).toDouble(),
    ),
  );
}

class TransitLeg {
  const TransitLeg({
    required this.mode,
    required this.line,
    required this.from,
    required this.to,
    required this.distanceKm,
    required this.minutes,
  });

  final String mode;
  final String line;
  final String from;
  final String to;
  final double distanceKm;
  final int minutes;
  bool get isWalk => mode == 'Walk';

  Map<String, dynamic> toJson() => {
    'mode': mode,
    'line': line,
    'from': from,
    'to': to,
    'distanceKm': distanceKm,
    'minutes': minutes,
  };

  factory TransitLeg.fromJson(Map<String, dynamic> json) => TransitLeg(
    mode: json['mode']?.toString() ?? 'Walk',
    line: json['line']?.toString() ?? '',
    from: json['from']?.toString() ?? '',
    to: json['to']?.toString() ?? '',
    distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0,
    minutes: (json['minutes'] as num?)?.toInt() ?? 0,
  );
}

class CommuteRoute {
  const CommuteRoute({
    required this.id,
    required this.name,
    required this.legs,
    required this.transitDistanceKm,
    required this.totalMinutes,
    required this.transfers,
  });

  final String id;
  final String name;
  final List<TransitLeg> legs;
  final double transitDistanceKm;
  final int totalMinutes;
  final int transfers;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'legs': legs.map((leg) => leg.toJson()).toList(),
    'transitDistanceKm': transitDistanceKm,
    'totalMinutes': totalMinutes,
    'transfers': transfers,
  };

  factory CommuteRoute.fromJson(Map<String, dynamic> json) => CommuteRoute(
    id: json['id']?.toString() ?? '',
    name: json['name']?.toString() ?? 'Route',
    legs: (json['legs'] as List? ?? const [])
        .whereType<Map>()
        .map((leg) => TransitLeg.fromJson(Map<String, dynamic>.from(leg)))
        .toList(),
    transitDistanceKm: (json['transitDistanceKm'] as num?)?.toDouble() ?? 0,
    totalMinutes: (json['totalMinutes'] as num?)?.toInt() ?? 0,
    transfers: (json['transfers'] as num?)?.toInt() ?? 0,
  );
}

class FareEstimate {
  const FareEstimate({required this.low, required this.high});
  final double low;
  final double high;
}

class MemberDeparture {
  const MemberDeparture({
    required this.name,
    required this.origin,
    required this.durationMinutes,
  });
  final String name;
  final String origin;
  final int durationMinutes;

  DateTime leaveAt(DateTime target) =>
      target.subtract(Duration(minutes: durationMinutes));
}

class CommuteFareRules {
  static const effectivity = '$commuteFareEffectivity fare table (prototype)';

  static FareEstimate estimate(CommuteRoute route, PassengerType passenger) {
    var low = 0.0;
    var high = 0.0;
    for (final leg in route.legs.where((leg) => !leg.isWalk)) {
      final rule =
          commuteFareReference[leg.mode] ??
          commuteFareReference['Traditional jeepney']!;
      // Mock route geometry carries a bounded distance interval (±0.25 km).
      // The add-on fare formula is then applied to each segment separately.
      final dLow = math.max(0, leg.distanceKm - 0.25).toDouble();
      final dHigh = leg.distanceKm + 0.25;
      low += _roundQuarter(_segmentFare(rule, dLow, passenger.hasDiscount));
      high += _roundQuarter(_segmentFare(rule, dHigh, passenger.hasDiscount));
    }
    return FareEstimate(low: low, high: high);
  }

  static double _segmentFare(
    CommuteFareRule rule,
    double distance,
    bool discounted,
  ) =>
      ((discounted ? rule.discountedBase : rule.regularBase) +
              (discounted ? rule.discountedPerKm : rule.regularPerKm) *
                  math.max(0, (distance - rule.includedKm).ceil()))
          .toDouble();

  static double _roundQuarter(double value) => (value * 4).round() / 4;
}
