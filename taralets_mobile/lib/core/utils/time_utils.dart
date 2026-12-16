/// Current Asia/Manila wall time represented as a timezone-free picker value.
DateTime manilaWallNow() {
  final manila = DateTime.now().toUtc().add(const Duration(hours: 8));
  return DateTime(manila.year, manila.month, manila.day, manila.hour,
      manila.minute, manila.second, manila.millisecond, manila.microsecond);
}
