import 'package:dio/dio.dart';

import '../../../../core/constants/api_endpoints.dart';
import '../../models/fragment.dart';

class FragmentService {
  FragmentService(this._dio);

  final Dio _dio;

  Future<List<Fragment>> fetchFragments() async {
    final response = await _dio.get(ApiEndpoints.fragments);
    final payload = response.data;

    if (payload is List) {
      return payload
          .whereType<Map<String, dynamic>>()
          .map(Fragment.fromJson)
          .toList();
    }

    if (payload is Map<String, dynamic> && payload['results'] is List) {
      final results = payload['results'] as List;
      return results
          .whereType<Map<String, dynamic>>()
          .map(Fragment.fromJson)
          .toList();
    }

    return const [];
  }

  Future<Fragment> createFragment(Fragment fragment) async {
    final response = await _dio.post(
      ApiEndpoints.fragments,
      data: fragment.toCreatePayload(),
    );

    return Fragment.fromJson(Map<String, dynamic>.from(response.data as Map));
  }
}
