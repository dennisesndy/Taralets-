class TripBudgetRange {
  const TripBudgetRange({required this.label, required this.maxBudget});

  final String label;
  final double maxBudget;
}

const tripBudgetRanges = <TripBudgetRange>[
  TripBudgetRange(label: '₱0–₱1,000', maxBudget: 1000),
  TripBudgetRange(label: '₱1,001–₱1,500', maxBudget: 1500),
  TripBudgetRange(label: '₱1,501–₱2,500', maxBudget: 2500),
  TripBudgetRange(label: '₱2,501–₱5,000', maxBudget: 5000),
  TripBudgetRange(label: '₱5,001–₱10,000', maxBudget: 10000),
];
