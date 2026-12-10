import 'package:flutter/material.dart';

/// Formats a [TimeOfDay] like `2:30 PM`.
String formatTimeOfDay(TimeOfDay time) {
  final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
  final minute = time.minute.toString().padLeft(2, '0');
  final period = time.period == DayPeriod.am ? 'AM' : 'PM';
  return '$hour:$minute $period';
}

/// Formats minutes like `5h 30m`.
String formatDuration(int minutes) {
  final hours = minutes ~/ 60;
  final mins = minutes % 60;
  if (hours == 0) return '${mins}m';
  if (mins == 0) return '${hours}h';
  return '${hours}h ${mins}m';
}

enum ItineraryStatus { draft, review, finalized }

extension ItineraryStatusLabel on ItineraryStatus {
  String get label => switch (this) {
    ItineraryStatus.draft => 'Draft',
    ItineraryStatus.review => 'In review',
    ItineraryStatus.finalized => 'Finalized',
  };
}

class ItineraryStop {
  const ItineraryStop({
    required this.id,
    required this.placeId,
    required this.name,
    required this.category,
    required this.icon,
    required this.startTime,
    required this.endTime,
    required this.durationMinutes,
    required this.budget,
    required this.travelMinutes,
    required this.travelCost,
    required this.area,
    this.dayNumber = 1,
    this.activityTags = const [],
    this.dietaryTags = const [],
    this.accessibilityTags = const [],
    this.groupScore = 0,
    this.budgetKnown = true,
    this.notes,
    this.latitude,
    this.longitude,
  });

  final String id;
  final int placeId;
  final String name;
  final String category;
  final String icon;
  final TimeOfDay startTime;
  final TimeOfDay endTime;
  final int durationMinutes;

  /// Budget in pesos. `0` means free.
  final int budget;
  final int travelMinutes;
  final int travelCost;
  final String area;
  final int dayNumber;
  final List<String> activityTags;
  final List<String> dietaryTags;
  final List<String> accessibilityTags;
  final double groupScore;
  final bool budgetKnown;
  final String? notes;
  final double? latitude;
  final double? longitude;

  bool get isMeetup => category.toLowerCase() == 'meetup';

  String get startLabel => formatTimeOfDay(startTime);
  String get endLabel => formatTimeOfDay(endTime);
  String get timeRange => '$startLabel – $endLabel';
  String get budgetLabel => !budgetKnown
      ? 'Cost not confirmed'
      : budget == 0
      ? 'Free'
      : '₱$budget';
  String get groupScoreLabel => '${(groupScore * 100).round()}%';

  String get travelLabel {
    if (travelMinutes == 0) return '';
    final cost = travelCost > 0 ? '₱$travelCost' : 'Free';
    return '$travelMinutes min travel · $cost';
  }
}

class ItineraryMember {
  const ItineraryMember({
    required this.name,
    this.reviewed = false,
    this.isCurrentUser = false,
    this.isLeader = false,
  });

  final String name;
  final bool reviewed;
  final bool isCurrentUser;
  final bool isLeader;

  ItineraryMember copyWith({bool? reviewed, bool? isLeader}) => ItineraryMember(
    name: name,
    reviewed: reviewed ?? this.reviewed,
    isCurrentUser: isCurrentUser,
    isLeader: isLeader ?? this.isLeader,
  );
}

class ItineraryDay {
  const ItineraryDay({required this.label, required this.stops});

  final String label;
  final List<ItineraryStop> stops;

  ItineraryDay copyWith({List<ItineraryStop>? stops}) =>
      ItineraryDay(label: label, stops: stops ?? this.stops);
}

class ItineraryPlan {
  const ItineraryPlan({
    required this.title,
    required this.dateLabel,
    required this.status,
    required this.days,
    required this.members,
    this.desiredPlacesPerDay,
    required this.groupPreferences,
    this.tripId,
    this.itineraryId,
    this.budgetExcludedStops = 0,
  });

  final String title;
  final String dateLabel;
  final ItineraryStatus status;
  final List<ItineraryDay> days;
  final List<ItineraryMember> members;
  final int? desiredPlacesPerDay;
  final List<String> groupPreferences;
  final String? tripId;
  final String? itineraryId;
  final int budgetExcludedStops;

  List<ItineraryStop> get stops => [for (final day in days) ...day.stops];

  int get totalStops => stops.length;
  int get totalDurationMinutes =>
      stops.fold(0, (sum, stop) => sum + stop.durationMinutes);
  int get totalTravelMinutes =>
      stops.fold(0, (sum, stop) => sum + stop.travelMinutes);
  int get totalBudget =>
      stops.fold(0, (sum, stop) => sum + stop.budget + stop.travelCost);
  bool get budgetEstimateComplete => stops.every((stop) => stop.budgetKnown);

  int get spanMinutes {
    return days.fold(0, (sum, day) {
      if (day.stops.isEmpty) return sum;
      final start = day.stops.first.startTime;
      final end = day.stops.last.endTime;
      final startMinutes = start.hour * 60 + start.minute;
      final endMinutes = end.hour * 60 + end.minute;
      final daySpan = endMinutes >= startMinutes
          ? endMinutes - startMinutes
          : (24 * 60 - startMinutes) + endMinutes;
      return sum + daySpan;
    });
  }

  String get startLabel => stops.isEmpty ? '—' : stops.first.startLabel;
  String get endLabel => stops.isEmpty ? '—' : stops.last.endLabel;
  String get spanLabel => formatDuration(spanMinutes);
  String get totalBudgetLabel => !budgetEstimateComplete
      ? 'Estimate incomplete'
      : totalBudget == 0
      ? 'Free'
      : '₱$totalBudget';
  String get totalTravelLabel => formatDuration(totalTravelMinutes);
  int get reviewedCount => members.where((member) => member.reviewed).length;
  bool get allReviewed => members.every((member) => member.reviewed);

  ItineraryPlan copyWith({
    String? title,
    String? dateLabel,
    ItineraryStatus? status,
    List<ItineraryDay>? days,
    List<ItineraryMember>? members,
    int? desiredPlacesPerDay,
    List<String>? groupPreferences,
    String? tripId,
    String? itineraryId,
    int? budgetExcludedStops,
  }) => ItineraryPlan(
    title: title ?? this.title,
    dateLabel: dateLabel ?? this.dateLabel,
    status: status ?? this.status,
    days: days ?? this.days,
    members: members ?? this.members,
    desiredPlacesPerDay: desiredPlacesPerDay ?? this.desiredPlacesPerDay,
    groupPreferences: groupPreferences ?? this.groupPreferences,
    tripId: tripId ?? this.tripId,
    itineraryId: itineraryId ?? this.itineraryId,
    budgetExcludedStops: budgetExcludedStops ?? this.budgetExcludedStops,
  );
}
