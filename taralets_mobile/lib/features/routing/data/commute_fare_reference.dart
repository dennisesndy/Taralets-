class CommuteFareRule {
  const CommuteFareRule({
    required this.regularBase,
    required this.discountedBase,
    required this.includedKm,
    required this.regularPerKm,
    required this.discountedPerKm,
  });

  final double regularBase;
  final double discountedBase;
  final int includedKm;
  final double regularPerKm;
  final double discountedPerKm;
}

/// Versioned prototype extract of the LTFRB fare table effective 28 Sep 2026.
/// It covers the vehicle classes currently emitted by the mock route source.
/// Source: PTV News, “LTFRB releases new matrices for PUV fare hikes effective
/// Sept. 28” (28 Sep 2026); rows use the published regular and student/senior/
/// PWD fare values. Verify against the active official matrix when refreshed.
const commuteFareEffectivity = '28 Sep 2026';
const commuteFareReference = <String, CommuteFareRule>{
  'Traditional jeepney': CommuteFareRule(
    regularBase: 14, discountedBase: 11.25, includedKm: 4,
    regularPerKm: 2, discountedPerKm: 1.60,
  ),
  'Modern jeepney': CommuteFareRule(
    regularBase: 17, discountedBase: 13.50, includedKm: 4,
    regularPerKm: 2.40, discountedPerKm: 1.92,
  ),
  'City bus': CommuteFareRule(
    regularBase: 15, discountedBase: 12, includedKm: 5,
    regularPerKm: 2.49, discountedPerKm: 1.99,
  ),
};
