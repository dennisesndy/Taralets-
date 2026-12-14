import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:taralets_mobile/features/routing/data/commute_models.dart';
import 'package:taralets_mobile/features/routing/data/commute_repository.dart';

void main() {
  group('commute fare and departure calculations', () {
    const route = CommuteRoute(
      id: 'test',
      name: 'test route',
      legs: [
        TransitLeg(
          mode: 'Traditional jeepney',
          line: 'test jeep',
          from: 'A',
          to: 'B',
          distanceKm: 5,
          minutes: 20,
        ),
        TransitLeg(
          mode: 'Walk',
          line: 'walk',
          from: 'B',
          to: 'C',
          distanceKm: 0.5,
          minutes: 5,
        ),
      ],
      transitDistanceKm: 5,
      totalMinutes: 25,
      transfers: 0,
    );

    test('fare range prices transit segments and excludes walking', () {
      final estimate = CommuteFareRules.estimate(route, PassengerType.regular);
      expect(estimate.low, 16);
      expect(estimate.high, 18);
    });

    test('eligible passenger fare is lower and keeps the same range basis', () {
      final regular = CommuteFareRules.estimate(route, PassengerType.regular);
      final student = CommuteFareRules.estimate(route, PassengerType.student);
      expect(student.low, lessThan(regular.low));
      expect(student.high, lessThan(regular.high));
    });

    test('required departure time is target arrival less route duration', () {
      final member = MemberDeparture(
        name: 'Ana', origin: 'Tondo', durationMinutes: 60,
      );
      expect(member.leaveAt(DateTime(2026, 12, 14, 10)), DateTime(2026, 12, 14, 9));
    });
  });

  test('different inputs return route results with corresponding durations', () async {
    final repository = MockCommuteRepository();
    const destination = CommutePlace(
      name: 'Plaza Roma', point: LatLng(14.5896, 120.9753),
    );
    const nearby = CommutePlace(
      name: 'Rizal Park', point: LatLng(14.5831, 120.9794),
    );
    const farther = CommutePlace(
      name: 'UST', point: LatLng(14.6091, 120.9890),
    );
    final shortRoutes = await repository.findRoutes(nearby, destination);
    final longRoutes = await repository.findRoutes(farther, destination);
    expect(shortRoutes, isNotEmpty);
    expect(longRoutes, isNotEmpty);
    expect(shortRoutes.first.totalMinutes, isNot(longRoutes.first.totalMinutes));
  });
}
