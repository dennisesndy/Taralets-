import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';

import '../core/network/api_endpoints.dart';
import '../core/utils/formatters.dart';
import '../core/utils/geo_boundary.dart';
import '../features/trip/data/models/member.dart';
import '../features/trip/data/models/trip_models.dart';
import 'package:flutter/foundation.dart';

// ---------------------------------------------------------------------------
// Bulletproof Parsing Helpers (To prevent silent Flutter crashes)
// ---------------------------------------------------------------------------

double _parseDouble(dynamic val, [double def = 0.0]) {
  if (val == null) return def;
  if (val is num) return val.toDouble();
  if (val is String) return double.tryParse(val) ?? def;
  return def;
}

int _parseInt(dynamic val, [int def = 0]) {
  if (val == null) return def;
  if (val is num) return val.toInt();
  if (val is String) return int.tryParse(val) ?? def;
  return def;
}

// ---------------------------------------------------------------------------
// Model
// ---------------------------------------------------------------------------

enum TripStatus { lobby, active, completed, cancelled }

TripStatus displayTripStatus(Trip trip) {
  if (trip.status == TripStatus.cancelled ||
      trip.status == TripStatus.completed) {
    return trip.status;
  }

  final date = trip.date?.toLocal();
  final endDate = date?.add(Duration(days: trip.durationDays - 1));
  final now = DateTime.now();
  if (endDate != null &&
      DateTime(
        endDate.year,
        endDate.month,
        endDate.day,
      ).isBefore(DateTime(now.year, now.month, now.day))) {
    return TripStatus.completed;
  }
  return trip.status;
}

class Trip {
  const Trip({
    required this.id,
    required this.code,
    required this.title,
    required this.status,
    required this.dateLabel,
    required this.longDate,
    required this.meetup,
    required this.meetupFull,
    required this.arrivalTarget,
    required this.leaderId,
    required this.members,
    this.description = '',
    this.date,
    this.durationDays = 1,
    this.wrapUp = '8:00 PM',
    this.latitude = 14.5896,
    this.longitude = 120.9753,
    this.spotsOpen = 0,
    this.onWayCount = 0,
    this.itineraryVisibility = 'private',
    this.sourceItineraryId,
  });

  final String id;
  final String code;
  final String title;
  final TripStatus status;
  final String dateLabel;
  final String longDate;
  final String meetup;
  final String meetupFull;
  final String arrivalTarget;
  final String leaderId;
  final List<Member> members;
  final String description;
  final DateTime? date;
  final int durationDays;
  final String wrapUp;
  final double latitude;
  final double longitude;
  final int spotsOpen;
  final int onWayCount;
  final String itineraryVisibility;
  final String? sourceItineraryId;

  int get memberCount => members.length;
  List<String> get memberNames => [for (final m in members) m.name];

  Member? get leaderMember {
    for (final m in members) {
      if (m.id == leaderId) return m;
    }
    return null;
  }

  String get leader => leaderMember?.name ?? '';
  int get readyCount => members.where((m) => m.isReady).length;
  bool get everyoneReady => members.every((m) => m.isReady);

  bool isLeader(String? userId) => userId != null && userId == leaderId;

  Trip copyWith({
    String? title,
    TripStatus? status,
    String? dateLabel,
    String? longDate,
    String? meetup,
    String? meetupFull,
    String? arrivalTarget,
    List<Member>? members,
    String? description,
    DateTime? date,
    int? durationDays,
    String? wrapUp,
    double? latitude,
    double? longitude,
    int? onWayCount,
  }) {
    return Trip(
      id: id,
      code: code,
      title: title ?? this.title,
      status: status ?? this.status,
      dateLabel: dateLabel ?? this.dateLabel,
      longDate: longDate ?? this.longDate,
      meetup: meetup ?? this.meetup,
      meetupFull: meetupFull ?? this.meetupFull,
      arrivalTarget: arrivalTarget ?? this.arrivalTarget,
      leaderId: leaderId,
      members: members ?? this.members,
      description: description ?? this.description,
      date: date ?? this.date,
      durationDays: durationDays ?? this.durationDays,
      wrapUp: wrapUp ?? this.wrapUp,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      spotsOpen: spotsOpen,
      onWayCount: onWayCount ?? this.onWayCount,
      itineraryVisibility: itineraryVisibility,
      sourceItineraryId: sourceItineraryId,
    );
  }

  factory Trip.fromJson(Map<String, dynamic> json) {
    TripStatus parseStatus(dynamic s) {
      if (s == null) return TripStatus.lobby;
      try {
        return TripStatus.values.byName(s.toString());
      } catch (_) {
        return TripStatus.lobby;
      }
    }

    DateTime? parseDate(dynamic d) {
      if (d == null || d.toString() == 'None' || d.toString().isEmpty)
        return null;
      try {
        return DateTime.parse(d.toString());
      } catch (_) {
        return null;
      }
    }

    return Trip(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Untitled Trip',
      status: parseStatus(json['status']),
      dateLabel: json['date_label']?.toString() ?? '',
      longDate: json['long_date']?.toString() ?? '',
      meetup: json['meetup']?.toString() ?? '',
      meetupFull: json['meetup_full']?.toString() ?? '',
      arrivalTarget: formatClockString(
        json['arrival_target']?.toString() ?? '',
      ),
      leaderId: json['leader_id']?.toString() ?? '',
      members: [
        if (json['members'] != null && json['members'] is List)
          for (final m in json['members'] as List)
            if (m is Map<String, dynamic>) Member.fromJson(m),
      ],
      description: json['description']?.toString() ?? '',
      date: parseDate(json['date']),
      durationDays: _parseInt(json['duration_days'], 1).clamp(1, 30),
      wrapUp: formatClockString(
        json['wrap_up']?.toString() ?? '',
        fallback: '8:00 PM',
      ),
      latitude: _parseDouble(json['latitude'], 14.5896),
      longitude: _parseDouble(json['longitude'], 120.9753),
      spotsOpen: _parseInt(json['spots_open'], 0),
      onWayCount: _parseInt(json['on_way_count'], 0),
      itineraryVisibility:
          json['itinerary_visibility']?.toString() ?? 'private',
      sourceItineraryId: json['source_itinerary_id']?.toString(),
    );
  }
}

// ---------------------------------------------------------------------------
// Exceptions
// ---------------------------------------------------------------------------

class TripException implements Exception {
  const TripException(this.title, this.message);
  final String title;
  final String message;

  @override
  String toString() => '$title: $message';
}

class InvalidTripCodeException extends TripException {
  const InvalidTripCodeException()
    : super(
        'Invalid room code',
        'We could not find a trip with that code. Check the code and try again.',
      );
}

class TripCodeExpiredException extends TripException {
  const TripCodeExpiredException()
    : super(
        'Room code expired',
        'This trip has ended or the code is no longer active. Ask the leader for a new one.',
      );
}

class NoItineraryException extends TripException {
  const NoItineraryException()
    : super('NO ITINERARY', 'No itinerary has been generated for this trip.');
}

class LeaderOnlyException extends TripException {
  const LeaderOnlyException([String action = 'edit this trip'])
    : super('LEADER PERMISSION REQUIRED', 'Only the trip leader can $action.');
}

// ---------------------------------------------------------------------------
// Contract
// ---------------------------------------------------------------------------

abstract class TripRepository {
  Future<Trip> findTripByCode(String code);
  Future<List<Trip>> getFriendsTrips({
    required double latitude,
    required double longitude,
  });
  Future<List<Map<String, dynamic>>> getAvailableItineraries();
  Future<void> requestToJoinTrip(String tripId);
  Future<Map<String, dynamic>> getTripJoinRequestStatus(String tripId);
  Future<List<Map<String, dynamic>>> getTripJoinRequests(String tripId);
  Future<void> resolveTripJoinRequest(
    String tripId,
    String requestId,
    bool approve,
  );
  Future<void> setItinerarySharing(String tripId, String visibility);
  Future<void> joinTrip(Trip trip);
  Future<List<Trip>> getMyTrips();
  Future<Trip> createTrip(CreateTripDto dto);
  Future<GroupPreferences?> getGroupPreferences(String tripId);
  Future<List<Map<String, dynamic>>> getGroupRecommendations(
    String tripId, {
    int radius = 3000,
    int limit = 30,
    int offset = 0,
  });
  Future<Map<String, dynamic>> generateItinerary(
    String tripId,
    List<String> placeIds, {
    String? date,
    String? startTime,
  });
  Future<Map<String, dynamic>> addItinerarySelections(
    String tripId,
    List<String> placeIds,
  );
  Future<Map<String, dynamic>> getItinerarySelections(String tripId);
  Future<Map<String, dynamic>> saveItineraryVotes(
    String tripId,
    List<String> placeIds,
  );
  Future<Map<String, dynamic>> getItinerary(String tripId);
  Future<Map<String, dynamic>> reorderItinerary(
    String tripId,
    List<int> placeIds,
  );
  Future<Map<String, dynamic>> reviewItinerary(String tripId, bool reviewed);
  Future<Map<String, dynamic>> lockItinerary(String tripId);
  Future<Map<String, dynamic>> unlockItinerary(String tripId);
  Future<Map<String, dynamic>> addItineraryStop(String tripId, int placeId);
  Future<void> updateGroupPreferences(String tripId, GroupPreferences prefs);
  Future<Trip> getTrip(String tripId);
  Future<Trip> updateTrip(Trip updatedTrip);
  Future<Trip> toggleMemberStatus(String tripId, String userId);
  Future<Trip> inviteMember(String tripId, String username);
  Future<Trip> startTrip(String tripId);
  Future<Trip> completeTrip(String tripId);
  Future<Trip> cancelTrip(String tripId);
  Future<Trip> leaveTrip(String tripId);
}

String generateRoomCode([Random? random]) {
  final rnd = random ?? Random();
  const letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
  final head = String.fromCharCodes(
    List.generate(4, (_) => letters.codeUnitAt(rnd.nextInt(letters.length))),
  );
  final digits = (10 + rnd.nextInt(90)).toString();
  return '$head-$digits';
}

// ---------------------------------------------------------------------------
// Live API Implementation
// ---------------------------------------------------------------------------

class ApiTripRepository implements TripRepository {
  final Dio _dio;

  ApiTripRepository(this._dio);

  String _handleError(DioException e, String defaultMessage) {
    if (e.response?.data is Map && e.response?.data['detail'] != null) {
      return e.response?.data['detail'].toString() ?? defaultMessage;
    }
    return defaultMessage;
  }

  @override
  Future<Trip> findTripByCode(String code) async {
    try {
      final res = await _dio.get(
        '${ApiEndpoints.apiPrefix}/trips/code/${code.toUpperCase()}',
      );
      return Trip.fromJson(res.data);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        throw const InvalidTripCodeException();
      } else if (e.response?.statusCode == 410) {
        throw const TripCodeExpiredException();
      }
      throw TripException(
        'SEARCH FAILED',
        _handleError(e, 'Could not find trip'),
      );
    }
  }

  @override
  Future<List<Trip>> getFriendsTrips({
    required double latitude,
    required double longitude,
  }) async {
    try {
      final response = await _dio.get(
        '${ApiEndpoints.apiPrefix}/trips/friends/available',
        queryParameters: {'latitude': latitude, 'longitude': longitude},
      );
      final rows = response.data as List? ?? const [];
      return rows
          .map((row) => Trip.fromJson(Map<String, dynamic>.from(row as Map)))
          .toList();
    } on DioException catch (e) {
      throw TripException(
        'TRIPS UNAVAILABLE',
        _handleError(e, 'Could not load trips from your friends.'),
      );
    }
  }

  @override
  Future<void> joinTrip(Trip trip) async {
    try {
      await _dio.post('${ApiEndpoints.apiPrefix}/trips/${trip.code}/join');
    } on DioException catch (e) {
      throw TripException(
        'JOIN FAILED',
        _handleError(e, 'Could not join trip'),
      );
    }
  }

  @override
  Future<List<Trip>> getMyTrips() async {
    try {
      final res = await _dio.get('${ApiEndpoints.apiPrefix}/trips/me');
      if (res.data == null) return [];

      final list = res.data as List;
      return list.map((e) => Trip.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        return [];
      }
      throw TripException(
        'LOAD FAILED',
        _handleError(e, 'Could not load your trips'),
      );
    } catch (e) {
      debugPrint("Parsing Error in getMyTrips: $e");
      throw TripException(
        'DATA ERROR',
        'Something went wrong while reading your trips.',
      );
    }
  }

  @override
  Future<Trip> createTrip(CreateTripDto dto) async {
    try {
      final res = await _dio.post(
        '${ApiEndpoints.apiPrefix}/trips',
        data: {
          'code': dto.code,
          'title': dto.title,
          'description': dto.description,
          'date': dto.date.toIso8601String(),
          'duration_days': dto.durationDays,
          'meetup_time': '${dto.meetupTime.hour}:${dto.meetupTime.minute}',
          'wrap_up_time': '${dto.wrapUpTime.hour}:${dto.wrapUpTime.minute}',
          'meetup_name': dto.meetupName,
          'latitude': dto.latitude,
          'longitude': dto.longitude,
          'member_names': dto.memberNames,
          'preferences': {
            'categories': dto.preferences.categories,
            'budget': dto.preferences.budget,
            'desired_places_per_day': dto.preferences.desiredPlacesPerDay,
          },
          if (dto.sourceItineraryId != null)
            'source_itinerary_id': dto.sourceItineraryId,
        },
      );
      return Trip.fromJson(res.data);
    } on DioException catch (e) {
      throw TripException(
        'CREATE FAILED',
        _handleError(e, 'Could not create trip'),
      );
    }
  }

  @override
  Future<List<Map<String, dynamic>>> getAvailableItineraries() async {
    final response = await _dio.get(
      '${ApiEndpoints.apiPrefix}/trips/friends/available-itineraries',
    );
    return (response.data as List? ?? const [])
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  @override
  Future<void> requestToJoinTrip(String tripId) async {
    await _dio.post('${ApiEndpoints.apiPrefix}/trips/$tripId/join-request');
  }

  @override
  Future<Map<String, dynamic>> getTripJoinRequestStatus(String tripId) async {
    final response = await _dio.get(
      '${ApiEndpoints.apiPrefix}/trips/$tripId/join-request-status',
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  @override
  Future<List<Map<String, dynamic>>> getTripJoinRequests(String tripId) async {
    final response = await _dio.get(
      '${ApiEndpoints.apiPrefix}/trips/$tripId/join-requests',
    );
    return (response.data as List? ?? const [])
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  @override
  Future<void> resolveTripJoinRequest(
    String tripId,
    String requestId,
    bool approve,
  ) async {
    await _dio.post(
      '${ApiEndpoints.apiPrefix}/trips/$tripId/join-requests/$requestId/${approve ? 'approve' : 'reject'}',
    );
  }

  @override
  Future<void> setItinerarySharing(String tripId, String visibility) async {
    await _dio.put(
      '${ApiEndpoints.apiPrefix}/trips/$tripId/sharing',
      data: {'visibility': visibility},
    );
  }

  @override
  Future<GroupPreferences?> getGroupPreferences(String tripId) async {
    final response = await _dio.get(
      '${ApiEndpoints.apiPrefix}/trips/$tripId/preferences',
    );

    return GroupPreferences.fromJson(response.data);
  }

  @override
  Future<List<Map<String, dynamic>>> getGroupRecommendations(
    String tripId, {
    int radius = 3000,
    int limit = 30,
    int offset = 0,
  }) async {
    try {
      final response = await _dio.get(
        '${ApiEndpoints.apiPrefix}/groups/$tripId/recommendations',
        queryParameters: {'radius': radius, 'limit': limit, 'offset': offset},
      );

      final payload = response.data;

      if (payload is! Map || payload['data'] is! List) {
        throw const TripException(
          'INVALID RESPONSE',
          'The recommendations response has an unexpected format.',
        );
      }

      final groupActivities = payload['group_activity_preferences'] is List
          ? List<String>.from(payload['group_activity_preferences'])
          : const <String>[];

      return (payload['data'] as List)
          .whereType<Map>()
          .map(
            (place) => {
              ...Map<String, dynamic>.from(place),
              '_group_activity_preferences': groupActivities,
            },
          )
          .toList();
    } on DioException catch (e) {
      throw TripException(
        'RECOMMENDATIONS FAILED',
        _handleError(
          e,
          'Could not load group recommendations. Please try again.',
        ),
      );
    }
  }

  @override
  Future<Map<String, dynamic>> generateItinerary(
    String tripId,
    List<String> placeIds, {
    String? date,
    String? startTime,
  }) async {
    try {
      final response = await _dio.post(
        '${ApiEndpoints.apiPrefix}/trips/$tripId/itinerary/generate',
        data: {
          'place_ids': placeIds,
          if (date != null && date.trim().isNotEmpty) 'date': date,
          if (startTime != null && startTime.trim().isNotEmpty)
            'start_time': startTime,
        },
      );

      final payload = response.data;

      if (payload is! Map || payload['data'] is! Map) {
        throw const TripException(
          'INVALID RESPONSE',
          'The itinerary response has an unexpected format.',
        );
      }

      return Map<String, dynamic>.from(payload['data'] as Map);
    } on DioException catch (e) {
      throw TripException(
        'ITINERARY FAILED',
        _handleError(e, 'Could not generate the itinerary. Please try again.'),
      );
    }
  }

  @override
  Future<Map<String, dynamic>> addItinerarySelections(
    String tripId,
    List<String> placeIds,
  ) async {
    try {
      final response = await _dio.post(
        '${ApiEndpoints.apiPrefix}/trips/$tripId/itinerary/selections',
        data: {'place_ids': placeIds},
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      throw TripException(
        'SELECTION FAILED',
        _handleError(e, 'Could not save the group selections'),
      );
    }
  }

  @override
  Future<Map<String, dynamic>> getItinerarySelections(String tripId) async {
    try {
      final response = await _dio.get(
        '${ApiEndpoints.apiPrefix}/trips/$tripId/itinerary/selections',
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      throw TripException(
        'VOTES FAILED',
        _handleError(e, 'Could not load group votes'),
      );
    }
  }

  @override
  Future<Map<String, dynamic>> saveItineraryVotes(
    String tripId,
    List<String> placeIds,
  ) async {
    try {
      final response = await _dio.put(
        '${ApiEndpoints.apiPrefix}/trips/$tripId/itinerary/votes',
        data: {'place_ids': placeIds},
      );
      return Map<String, dynamic>.from(response.data as Map);
    } on DioException catch (e) {
      throw TripException(
        'VOTE FAILED',
        _handleError(e, 'Could not save your votes'),
      );
    }
  }

  @override
  Future<Map<String, dynamic>> getItinerary(String tripId) async {
    try {
      final response = await _dio.get(
        '${ApiEndpoints.apiPrefix}/trips/$tripId/itinerary',
      );
      final payload = response.data;
      if (payload is Map && payload['data'] is Map) {
        return Map<String, dynamic>.from(payload['data'] as Map);
      }
      throw const TripException(
        'INVALID RESPONSE',
        'The itinerary response has an unexpected format.',
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        throw const NoItineraryException();
      }
      throw TripException(
        'ITINERARY FAILED',
        _handleError(e, 'Could not load the saved itinerary'),
      );
    }
  }

  @override
  Future<Map<String, dynamic>> reorderItinerary(
    String tripId,
    List<int> placeIds,
  ) async {
    try {
      final response = await _dio.put(
        '${ApiEndpoints.apiPrefix}/trips/$tripId/itinerary/order',
        data: {'place_ids': placeIds},
      );
      final payload = response.data;
      if (payload is Map && payload['data'] is Map) {
        return Map<String, dynamic>.from(payload['data'] as Map);
      }
      throw const TripException(
        'INVALID RESPONSE',
        'The itinerary response has an unexpected format.',
      );
    } on DioException catch (e) {
      throw TripException(
        'ORDER FAILED',
        _handleError(e, 'Could not save the itinerary order'),
      );
    }
  }

  @override
  Future<Map<String, dynamic>> reviewItinerary(
    String tripId,
    bool reviewed,
  ) async {
    try {
      final response = await _dio.put(
        '${ApiEndpoints.apiPrefix}/trips/$tripId/itinerary/review',
        data: {'reviewed': reviewed},
      );
      final payload = response.data;
      if (payload is Map && payload['data'] is Map) {
        return Map<String, dynamic>.from(payload['data'] as Map);
      }
      throw const TripException(
        'INVALID RESPONSE',
        'The review response has an unexpected format.',
      );
    } on DioException catch (e) {
      throw TripException(
        'REVIEW FAILED',
        _handleError(e, 'Could not save your itinerary review'),
      );
    }
  }

  @override
  Future<Map<String, dynamic>> lockItinerary(String tripId) async {
    try {
      final response = await _dio.post(
        '${ApiEndpoints.apiPrefix}/trips/$tripId/itinerary/lock',
      );
      final payload = response.data;
      if (payload is Map && payload['data'] is Map) {
        return Map<String, dynamic>.from(payload['data'] as Map);
      }
      throw const TripException(
        'INVALID RESPONSE',
        'The lock response has an unexpected format.',
      );
    } on DioException catch (e) {
      throw TripException(
        'LOCK FAILED',
        _handleError(e, 'Could not lock the itinerary'),
      );
    }
  }

  @override
  Future<Map<String, dynamic>> unlockItinerary(String tripId) async {
    try {
      final response = await _dio.post(
        '${ApiEndpoints.apiPrefix}/trips/$tripId/itinerary/unlock',
      );
      final payload = response.data;
      if (payload is Map && payload['data'] is Map) {
        return Map<String, dynamic>.from(payload['data'] as Map);
      }
      throw const TripException(
        'INVALID RESPONSE',
        'The unlock response has an unexpected format.',
      );
    } on DioException catch (e) {
      throw TripException(
        'UNLOCK FAILED',
        _handleError(e, 'Could not reopen the itinerary for editing'),
      );
    }
  }

  @override
  Future<Map<String, dynamic>> addItineraryStop(
    String tripId,
    int placeId,
  ) async {
    try {
      final response = await _dio.post(
        '${ApiEndpoints.apiPrefix}/trips/$tripId/itinerary/stops',
        data: {'place_id': placeId},
      );
      final payload = response.data;
      if (payload is Map && payload['data'] is Map) {
        return Map<String, dynamic>.from(payload['data'] as Map);
      }
      throw const TripException(
        'INVALID RESPONSE',
        'The updated itinerary response has an unexpected format.',
      );
    } on DioException catch (e) {
      throw TripException(
        'ADD PLACE FAILED',
        _handleError(e, 'Could not add this place to the itinerary'),
      );
    }
  }

  @override
  Future<void> updateGroupPreferences(
    String tripId,
    GroupPreferences preferences,
  ) async {
    await _dio.put(
      '${ApiEndpoints.apiPrefix}/trips/$tripId/preferences',
      data: {
        'categories': preferences.categories,
        'budget': preferences.budget,
        'desired_places_per_day': preferences.desiredPlacesPerDay,
      },
    );
  }

  @override
  Future<Trip> getTrip(String tripId) async {
    try {
      final res = await _dio.get('${ApiEndpoints.apiPrefix}/trips/$tripId');
      return Trip.fromJson(res.data);
    } on DioException catch (e) {
      throw TripException(
        'LOAD FAILED',
        _handleError(e, 'Could not load trip details'),
      );
    }
  }

  @override
  Future<Trip> updateTrip(Trip updatedTrip) async {
    if (!GeoBoundary.isWithinMetroManila(
      updatedTrip.latitude,
      updatedTrip.longitude,
    )) {
      throw const TripException(
        'OUT OF BOUNDARY',
        'This meetup location is outside the supported Metro Manila area.',
      );
    }

    try {
      final res = await _dio.put(
        '${ApiEndpoints.apiPrefix}/trips/${updatedTrip.id}',
        data: {
          'title': updatedTrip.title,
          'description': updatedTrip.description,
          'date': updatedTrip.date?.toIso8601String(),
          'duration_days': updatedTrip.durationDays,
          'date_label': updatedTrip.dateLabel,
          'long_date': updatedTrip.longDate,
          'arrival_target': updatedTrip.arrivalTarget,
          'wrap_up': updatedTrip.wrapUp,
          'meetup': updatedTrip.meetup,
          'meetup_full': updatedTrip.meetupFull,
          'latitude': updatedTrip.latitude,
          'longitude': updatedTrip.longitude,
        },
      );
      return Trip.fromJson(res.data);
    } on DioException catch (e) {
      throw TripException(
        'UPDATE FAILED',
        _handleError(e, 'Could not update the trip'),
      );
    }
  }

  @override
  Future<Trip> toggleMemberStatus(String tripId, String userId) async {
    try {
      final res = await _dio.post(
        '${ApiEndpoints.apiPrefix}/trips/$tripId/members/$userId/toggle-ready',
      );
      return Trip.fromJson(res.data);
    } on DioException catch (e) {
      throw TripException(
        'STATUS FAILED',
        _handleError(e, 'Could not change readiness status'),
      );
    }
  }

  @override
  Future<Trip> inviteMember(String tripId, String username) async {
    try {
      final res = await _dio.post(
        '${ApiEndpoints.apiPrefix}/trips/$tripId/invite',
        data: {'username': username},
      );
      return Trip.fromJson(res.data);
    } on DioException catch (e) {
      throw TripException(
        'INVITE FAILED',
        _handleError(e, 'Could not invite user'),
      );
    }
  }

  @override
  Future<Trip> startTrip(String tripId) async {
    try {
      final res = await _dio.post(
        '${ApiEndpoints.apiPrefix}/trips/$tripId/start',
      );
      return Trip.fromJson(res.data);
    } on DioException catch (e) {
      throw TripException(
        'START FAILED',
        _handleError(e, 'Could not start the trip'),
      );
    }
  }

  @override
  Future<Trip> completeTrip(String tripId) async {
    try {
      final res = await _dio.post(
        '${ApiEndpoints.apiPrefix}/trips/$tripId/complete',
      );
      return Trip.fromJson(res.data);
    } on DioException catch (e) {
      throw TripException(
        'COMPLETE FAILED',
        _handleError(e, 'Could not complete the trip'),
      );
    }
  }

  @override
  Future<Trip> cancelTrip(String tripId) async {
    try {
      final res = await _dio.post(
        '${ApiEndpoints.apiPrefix}/trips/$tripId/cancel',
      );
      return Trip.fromJson(res.data);
    } on DioException catch (e) {
      throw TripException(
        'CANCEL FAILED',
        _handleError(e, 'Could not cancel the trip'),
      );
    }
  }

  @override
  Future<Trip> leaveTrip(String tripId) async {
    try {
      final res = await _dio.post(
        '${ApiEndpoints.apiPrefix}/trips/$tripId/leave',
      );
      return Trip.fromJson(res.data);
    } on DioException catch (e) {
      throw TripException(
        'LEAVE FAILED',
        _handleError(e, 'Could not leave the trip'),
      );
    }
  }
}

class MockTripRepository implements TripRepository {
  MockTripRepository({
    this.latency = const Duration(milliseconds: 100),
    this.currentUserId = 'user_001',
  });

  final Duration latency;
  final String currentUserId;

  final List<Trip> _trips = [];

  @override
  Future<Trip> findTripByCode(String code) async {
    final match = _trips.where((t) => t.code == code.toUpperCase()).firstOrNull;
    if (match == null) throw const InvalidTripCodeException();
    return match;
  }

  @override
  Future<List<Trip>> getFriendsTrips({
    required double latitude,
    required double longitude,
  }) async => [];

  @override
  Future<List<Map<String, dynamic>>> getAvailableItineraries() async => [];

  @override
  Future<void> requestToJoinTrip(String tripId) async {}

  @override
  Future<Map<String, dynamic>> getTripJoinRequestStatus(String tripId) async =>
      {'trip_id': tripId, 'status': 'pending'};

  @override
  Future<List<Map<String, dynamic>>> getTripJoinRequests(String tripId) async =>
      [];

  @override
  Future<void> resolveTripJoinRequest(
    String tripId,
    String requestId,
    bool approve,
  ) async {}

  @override
  Future<void> setItinerarySharing(String tripId, String visibility) async {}

  @override
  Future<void> joinTrip(Trip trip) async {
    if (!_trips.any((t) => t.id == trip.id)) _trips.add(trip);
  }

  @override
  Future<List<Trip>> getMyTrips() async => List.unmodifiable(_trips);

  @override
  Future<Trip> createTrip(CreateTripDto dto) async {
    final trip = Trip(
      id: 'trip_${DateTime.now().millisecondsSinceEpoch}',
      code: dto.code,
      title: dto.title,
      status: TripStatus.lobby,
      dateLabel: 'Today',
      longDate: 'Today',
      meetup: dto.meetupName,
      meetupFull: dto.meetupName,
      arrivalTarget: '2:30 PM',
      leaderId: currentUserId,
      members: const [],
      latitude: dto.latitude,
      longitude: dto.longitude,
      sourceItineraryId: dto.sourceItineraryId,
    );
    _trips.add(trip);
    return trip;
  }

  @override
  Future<GroupPreferences?> getGroupPreferences(String tripId) async => null;

  @override
  Future<List<Map<String, dynamic>>> getGroupRecommendations(
    String tripId, {
    int radius = 3000,
    int limit = 30,
    int offset = 0,
  }) async {
    return [];
  }

  @override
  Future<Map<String, dynamic>> generateItinerary(
    String tripId,
    List<String> placeIds, {
    String? date,
    String? startTime,
  }) async {
    throw const TripException(
      'NOT CONNECTED',
      'Real itinerary generation needs the live API.',
    );
  }

  @override
  Future<Map<String, dynamic>> addItinerarySelections(
    String tripId,
    List<String> placeIds,
  ) async => {};

  @override
  Future<Map<String, dynamic>> getItinerarySelections(String tripId) async => {
    'selections': [],
    'members': [],
  };

  @override
  Future<Map<String, dynamic>> saveItineraryVotes(
    String tripId,
    List<String> placeIds,
  ) async => {'selections': [], 'members': []};

  @override
  Future<Map<String, dynamic>> getItinerary(String tripId) async =>
      throw const TripException('NOT FOUND', 'No itinerary is available.');

  @override
  Future<Map<String, dynamic>> reorderItinerary(
    String tripId,
    List<int> placeIds,
  ) async => throw const TripException(
    'NOT CONNECTED',
    'Reordering the itinerary needs the live API.',
  );

  @override
  Future<Map<String, dynamic>> reviewItinerary(
    String tripId,
    bool reviewed,
  ) async => throw const TripException(
    'NOT CONNECTED',
    'Itinerary reviews need the live API.',
  );

  @override
  Future<Map<String, dynamic>> lockItinerary(String tripId) async =>
      throw const TripException(
        'NOT CONNECTED',
        'Locking the itinerary needs the live API.',
      );

  @override
  Future<Map<String, dynamic>> unlockItinerary(String tripId) async =>
      throw const TripException(
        'NOT CONNECTED',
        'Reopening the itinerary needs the live API.',
      );

  @override
  Future<Map<String, dynamic>> addItineraryStop(
    String tripId,
    int placeId,
  ) async => throw const TripException(
    'NOT CONNECTED',
    'Adding to this itinerary needs the live API.',
  );

  @override
  Future<void> updateGroupPreferences(
    String tripId,
    GroupPreferences prefs,
  ) async {}

  @override
  Future<Trip> getTrip(String tripId) async =>
      _trips.firstWhere((t) => t.id == tripId);

  @override
  Future<Trip> updateTrip(Trip updatedTrip) async => updatedTrip;

  @override
  Future<Trip> toggleMemberStatus(String tripId, String userId) async =>
      _trips.firstWhere((t) => t.id == tripId);

  @override
  Future<Trip> inviteMember(String tripId, String username) async =>
      _trips.firstWhere((t) => t.id == tripId);

  @override
  Future<Trip> startTrip(String tripId) async =>
      _trips.firstWhere((t) => t.id == tripId);

  @override
  Future<Trip> completeTrip(String tripId) async =>
      _trips.firstWhere((t) => t.id == tripId);

  @override
  Future<Trip> cancelTrip(String tripId) async {
    final index = _trips.indexWhere((t) => t.id == tripId);
    if (index != -1) {
      _trips[index] = _trips[index].copyWith(status: TripStatus.cancelled);
      return _trips[index];
    }
    throw const TripException('ERROR', 'Trip not found');
  }

  @override
  Future<Trip> leaveTrip(String tripId) async {
    final index = _trips.indexWhere((t) => t.id == tripId);
    if (index != -1) {
      final updatedMembers = _trips[index].members
          .where((m) => m.id != currentUserId)
          .toList();
      _trips[index] = _trips[index].copyWith(members: updatedMembers);
      return _trips[index];
    }
    throw const TripException('ERROR', 'Trip not found');
  }
}
