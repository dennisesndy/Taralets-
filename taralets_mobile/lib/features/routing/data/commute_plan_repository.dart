import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/dio_client.dart';

abstract interface class CommutePlanRepository {
  Future<Map<String, dynamic>?> getMyPlan(String tripId);
  Future<void> saveMyPlan(String tripId, Map<String, dynamic> plan);
  Future<Map<String, dynamic>> getGroupPlan(String tripId);
  Future<Map<String, dynamic>> saveGroupPlan(
    String tripId,
    Map<String, dynamic> plan,
  );
  Future<Map<String, dynamic>> vote(String tripId, String routeId);
  Future<Map<String, dynamic>> finalize(String tripId);
}

class ApiCommutePlanRepository implements CommutePlanRepository {
  ApiCommutePlanRepository(this._dio);
  final Dio _dio;
  String _path(String tripId, [String suffix = '']) =>
      '${ApiEndpoints.apiPrefix}/trips/$tripId/commute$suffix';

  @override
  Future<Map<String, dynamic>?> getMyPlan(String tripId) async {
    final response = await _dio.get(_path(tripId, '/me'));
    final plan = (response.data as Map?)?['plan'];
    return plan is Map ? Map<String, dynamic>.from(plan) : null;
  }

  @override
  Future<void> saveMyPlan(String tripId, Map<String, dynamic> plan) async {
    await _dio.put(_path(tripId, '/me'), data: plan);
  }

  @override
  Future<Map<String, dynamic>> getGroupPlan(String tripId) async {
    final response = await _dio.get(_path(tripId, '/group'));
    return Map<String, dynamic>.from(response.data as Map);
  }

  @override
  Future<Map<String, dynamic>> saveGroupPlan(
    String tripId,
    Map<String, dynamic> plan,
  ) async {
    final response = await _dio.put(_path(tripId, '/group'), data: plan);
    return Map<String, dynamic>.from(response.data as Map);
  }

  @override
  Future<Map<String, dynamic>> vote(String tripId, String routeId) async {
    final response = await _dio.put(
      _path(tripId, '/group/vote'),
      data: {'route_id': routeId},
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  @override
  Future<Map<String, dynamic>> finalize(String tripId) async {
    final response = await _dio.post(_path(tripId, '/group/finalize'));
    return Map<String, dynamic>.from(response.data as Map);
  }
}

final commutePlanRepositoryProvider = Provider<CommutePlanRepository>(
  (ref) => ApiCommutePlanRepository(ref.watch(dioProvider)),
);
