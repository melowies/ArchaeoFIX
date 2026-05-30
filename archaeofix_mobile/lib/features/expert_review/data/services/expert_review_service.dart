import 'package:dio/dio.dart';

import '../../../../core/constants/api_endpoints.dart';
import '../models/expert_review_models.dart';

class ExpertReviewService {
  ExpertReviewService(this._dio);

  final Dio _dio;

  Future<Map<String, dynamic>> fetchDashboard() async {
    final response = await _dio.get(ApiEndpoints.expertDashboard);
    return ExpertJson.asMap(response.data);
  }

  Future<Map<String, dynamic>> fetchQueue({
    ExpertQueueQuery query = const ExpertQueueQuery(),
  }) async {
    final response = await _dio.get(
      ApiEndpoints.expertQueue,
      queryParameters: query.toQueryParameters(),
    );
    return ExpertJson.asMap(response.data);
  }

  Future<Map<String, dynamic>> fetchActivity({
    ExpertActivityQuery query = const ExpertActivityQuery(),
  }) async {
    final response = await _dio.get(
      ApiEndpoints.expertActivity,
      queryParameters: query.toQueryParameters(),
    );
    return ExpertJson.asMap(response.data);
  }

  Future<Map<String, dynamic>> fetchCaseReview(int fragmentId) async {
    final response = await _dio.get(ApiEndpoints.expertCaseReview(fragmentId));
    return ExpertJson.asMap(response.data);
  }

  Future<Map<String, dynamic>> fetchBrokenEdges(int fragmentId) async {
    final response = await _dio.get(ApiEndpoints.expertBrokenEdges(fragmentId));
    return ExpertJson.asMap(response.data);
  }

  Future<Map<String, dynamic>> updateBrokenEdgeReview(
    int fragmentId,
    int candidateId, {
    required String reviewStatus,
    String? note,
  }) async {
    final response = await _dio.post(
      ApiEndpoints.expertBrokenEdgeReview(fragmentId, candidateId),
      data: {
        'review_status': reviewStatus,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return ExpertJson.asMap(response.data);
  }

  Future<Map<String, dynamic>> fetchMatchExplorer(
    int fragmentId, {
    ExpertMatchExplorerQuery query = const ExpertMatchExplorerQuery(),
  }) async {
    final response = await _dio.get(
      ApiEndpoints.expertMatchExplorer(fragmentId),
      queryParameters: query.toQueryParameters(),
    );
    return ExpertJson.asMap(response.data);
  }

  Future<Map<String, dynamic>> fetchComparison(
    int fragmentId, {
    int? candidateId,
    int? candidateFragmentId,
  }) async {
    final response = await _dio.get(
      ApiEndpoints.expertComparison(fragmentId),
      queryParameters: {
        ...?candidateId == null ? null : {'candidate_id': candidateId},
        ...?candidateFragmentId == null
            ? null
            : {'candidate_fragment_id': candidateFragmentId},
      },
    );
    return ExpertJson.asMap(response.data);
  }

  Future<Map<String, dynamic>> submitDecision(
    int fragmentId, {
    int? candidateId,
    int? candidateFragmentId,
    required String decision,
    String? note,
  }) async {
    final response = await _dio.post(
      ApiEndpoints.expertDecision(fragmentId),
      data: {
        ...?candidateId == null ? null : {'candidate_id': candidateId},
        ...?candidateFragmentId == null
            ? null
            : {'candidate_fragment_id': candidateFragmentId},
        'decision': decision,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return ExpertJson.asMap(response.data);
  }
}
