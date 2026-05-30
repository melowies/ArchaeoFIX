import '../models/expert_review_models.dart';
import '../services/expert_review_service.dart';

class ExpertReviewRepository {
  ExpertReviewRepository({required ExpertReviewService expertReviewService})
    : _expertReviewService = expertReviewService;

  final ExpertReviewService _expertReviewService;

  Future<Map<String, dynamic>> fetchDashboard() {
    return _expertReviewService.fetchDashboard();
  }

  Future<Map<String, dynamic>> fetchQueue({
    ExpertQueueQuery query = const ExpertQueueQuery(),
  }) {
    return _expertReviewService.fetchQueue(query: query);
  }

  Future<Map<String, dynamic>> fetchActivity({
    ExpertActivityQuery query = const ExpertActivityQuery(),
  }) {
    return _expertReviewService.fetchActivity(query: query);
  }

  Future<Map<String, dynamic>> fetchCaseReview(int fragmentId) {
    return _expertReviewService.fetchCaseReview(fragmentId);
  }

  Future<Map<String, dynamic>> fetchBrokenEdges(int fragmentId) {
    return _expertReviewService.fetchBrokenEdges(fragmentId);
  }

  Future<Map<String, dynamic>> updateBrokenEdgeReview(
    int fragmentId,
    int candidateId, {
    required String reviewStatus,
    String? note,
  }) {
    return _expertReviewService.updateBrokenEdgeReview(
      fragmentId,
      candidateId,
      reviewStatus: reviewStatus,
      note: note,
    );
  }

  Future<Map<String, dynamic>> fetchMatchExplorer(
    int fragmentId, {
    ExpertMatchExplorerQuery query = const ExpertMatchExplorerQuery(),
  }) {
    return _expertReviewService.fetchMatchExplorer(fragmentId, query: query);
  }

  Future<Map<String, dynamic>> fetchComparison(
    int fragmentId, {
    int? candidateId,
    int? candidateFragmentId,
  }) {
    return _expertReviewService.fetchComparison(
      fragmentId,
      candidateId: candidateId,
      candidateFragmentId: candidateFragmentId,
    );
  }

  Future<Map<String, dynamic>> submitDecision(
    int fragmentId, {
    int? candidateId,
    int? candidateFragmentId,
    required String decision,
    String? note,
  }) {
    return _expertReviewService.submitDecision(
      fragmentId,
      candidateId: candidateId,
      candidateFragmentId: candidateFragmentId,
      decision: decision,
      note: note,
    );
  }
}
