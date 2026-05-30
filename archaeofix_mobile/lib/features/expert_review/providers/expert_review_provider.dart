import 'package:flutter/foundation.dart';

import '../../../core/utils/error_parser.dart';
import '../data/models/expert_review_models.dart';
import '../data/repositories/expert_review_repository.dart';

class ExpertReviewProvider extends ChangeNotifier {
  ExpertReviewProvider({required ExpertReviewRepository expertReviewRepository})
    : _expertReviewRepository = expertReviewRepository;

  final ExpertReviewRepository _expertReviewRepository;

  Map<String, dynamic>? _dashboardData;
  Map<String, dynamic>? _queueData;
  ExpertQueueQuery _queueQuery = const ExpertQueueQuery();
  Map<String, dynamic>? _activityData;
  ExpertActivityQuery _activityQuery = const ExpertActivityQuery();
  Map<String, dynamic>? _caseReviewData;
  int? _caseReviewFragmentId;
  Map<String, dynamic>? _matchExplorerData;
  int? _matchExplorerFragmentId;
  ExpertMatchExplorerQuery _matchExplorerQuery =
      const ExpertMatchExplorerQuery();
  Map<String, dynamic>? _comparisonData;
  String? _comparisonKey;
  bool _isDashboardLoading = false;
  bool _isQueueLoading = false;
  bool _isActivityLoading = false;
  bool _isCaseReviewLoading = false;
  bool _isMatchExplorerLoading = false;
  bool _isComparisonLoading = false;
  bool _isDecisionSubmitting = false;
  bool _isBrokenEdgeReviewSubmitting = false;
  String? _errorMessage;

  Map<String, dynamic>? get dashboardData => _dashboardData;
  Map<String, dynamic>? get queueData => _queueData;
  ExpertQueueQuery get queueQuery => _queueQuery;
  Map<String, dynamic>? get activityData => _activityData;
  ExpertActivityQuery get activityQuery => _activityQuery;
  Map<String, dynamic>? get caseReviewData => _caseReviewData;
  int? get caseReviewFragmentId => _caseReviewFragmentId;
  Map<String, dynamic>? get matchExplorerData => _matchExplorerData;
  int? get matchExplorerFragmentId => _matchExplorerFragmentId;
  ExpertMatchExplorerQuery get matchExplorerQuery => _matchExplorerQuery;
  Map<String, dynamic>? get comparisonData => _comparisonData;
  String? get comparisonKey => _comparisonKey;
  bool get isDashboardLoading => _isDashboardLoading;
  bool get isQueueLoading => _isQueueLoading;
  bool get isActivityLoading => _isActivityLoading;
  bool get isCaseReviewLoading => _isCaseReviewLoading;
  bool get isMatchExplorerLoading => _isMatchExplorerLoading;
  bool get isComparisonLoading => _isComparisonLoading;
  bool get isDecisionSubmitting => _isDecisionSubmitting;
  bool get isBrokenEdgeReviewSubmitting => _isBrokenEdgeReviewSubmitting;
  String? get errorMessage => _errorMessage;

  Future<void> loadDashboard({bool forceRefresh = false}) async {
    if (_isDashboardLoading) {
      return;
    }
    if (_dashboardData != null && !forceRefresh) {
      return;
    }

    _isDashboardLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _dashboardData = await _expertReviewRepository.fetchDashboard();
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to load the expert review dashboard.',
      );
    } finally {
      _isDashboardLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadQueue({
    ExpertQueueQuery query = const ExpertQueueQuery(),
    bool forceRefresh = false,
  }) async {
    if (_isQueueLoading) {
      return;
    }
    final sameQuery =
        query.search == _queueQuery.search &&
        query.status == _queueQuery.status &&
        query.aiOnly == _queueQuery.aiOnly;
    if (_queueData != null && sameQuery && !forceRefresh) {
      return;
    }

    _isQueueLoading = true;
    _queueQuery = query;
    _errorMessage = null;
    notifyListeners();

    try {
      _queueData = await _expertReviewRepository.fetchQueue(query: query);
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to load the expert review queue.',
      );
    } finally {
      _isQueueLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadActivity({
    ExpertActivityQuery query = const ExpertActivityQuery(),
    bool forceRefresh = false,
  }) async {
    if (_isActivityLoading) {
      return;
    }
    final sameQuery =
        query.person == _activityQuery.person &&
        query.role == _activityQuery.role &&
        query.activityType == _activityQuery.activityType &&
        query.unitCode == _activityQuery.unitCode &&
        query.dateFrom == _activityQuery.dateFrom &&
        query.dateTo == _activityQuery.dateTo;
    if (_activityData != null && sameQuery && !forceRefresh) {
      return;
    }

    _isActivityLoading = true;
    _activityQuery = query;
    _errorMessage = null;
    notifyListeners();

    try {
      _activityData = await _expertReviewRepository.fetchActivity(query: query);
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to load expert activity.',
      );
    } finally {
      _isActivityLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadCaseReview(
    int fragmentId, {
    bool forceRefresh = false,
  }) async {
    if (_isCaseReviewLoading) {
      return;
    }
    if (_caseReviewData != null &&
        _caseReviewFragmentId == fragmentId &&
        !forceRefresh) {
      return;
    }

    _isCaseReviewLoading = true;
    _caseReviewFragmentId = fragmentId;
    _caseReviewData = null;
    _errorMessage = null;
    notifyListeners();

    try {
      _caseReviewData = await _expertReviewRepository.fetchCaseReview(
        fragmentId,
      );
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to load this expert case review.',
      );
    } finally {
      _isCaseReviewLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadMatchExplorer(
    int fragmentId, {
    ExpertMatchExplorerQuery query = const ExpertMatchExplorerQuery(),
    bool forceRefresh = false,
  }) async {
    if (_isMatchExplorerLoading) {
      return;
    }
    final sameRequest =
        _matchExplorerFragmentId == fragmentId &&
        _matchExplorerQuery.mode == query.mode &&
        _matchExplorerQuery.search == query.search &&
        _matchExplorerQuery.siteId == query.siteId &&
        _matchExplorerQuery.unitId == query.unitId &&
        _matchExplorerQuery.material == query.material &&
        _matchExplorerQuery.context == query.context &&
        _matchExplorerQuery.dateFrom == query.dateFrom &&
        _matchExplorerQuery.dateTo == query.dateTo;
    if (_matchExplorerData != null && sameRequest && !forceRefresh) {
      return;
    }

    _isMatchExplorerLoading = true;
    _matchExplorerFragmentId = fragmentId;
    _matchExplorerQuery = query;
    _matchExplorerData = null;
    _errorMessage = null;
    notifyListeners();

    try {
      _matchExplorerData = await _expertReviewRepository.fetchMatchExplorer(
        fragmentId,
        query: query,
      );
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to load comparison candidates.',
      );
    } finally {
      _isMatchExplorerLoading = false;
      notifyListeners();
    }
  }

  Future<Map<String, dynamic>?> updateBrokenEdgeReview(
    int fragmentId,
    int candidateId, {
    required String reviewStatus,
    String? note,
  }) async {
    if (_isBrokenEdgeReviewSubmitting) {
      return null;
    }

    _isBrokenEdgeReviewSubmitting = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _expertReviewRepository.updateBrokenEdgeReview(
        fragmentId,
        candidateId,
        reviewStatus: reviewStatus,
        note: note,
      );
      _mergeBrokenEdgeReviewResult(fragmentId, result);
      notifyListeners();
      return result;
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to update this broken-edge review.',
      );
      notifyListeners();
      return null;
    } finally {
      _isBrokenEdgeReviewSubmitting = false;
      notifyListeners();
    }
  }

  Future<void> loadComparison(
    int fragmentId, {
    int? candidateId,
    int? candidateFragmentId,
    bool forceRefresh = false,
  }) async {
    if (_isComparisonLoading) {
      return;
    }
    final key = _comparisonCacheKey(
      fragmentId,
      candidateId: candidateId,
      candidateFragmentId: candidateFragmentId,
    );
    if (_comparisonData != null && _comparisonKey == key && !forceRefresh) {
      return;
    }

    _isComparisonLoading = true;
    _comparisonKey = key;
    _comparisonData = null;
    _errorMessage = null;
    notifyListeners();

    try {
      _comparisonData = await _expertReviewRepository.fetchComparison(
        fragmentId,
        candidateId: candidateId,
        candidateFragmentId: candidateFragmentId,
      );
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to load the fragment comparison.',
      );
    } finally {
      _isComparisonLoading = false;
      notifyListeners();
    }
  }

  Future<Map<String, dynamic>?> submitDecision(
    int fragmentId, {
    int? candidateId,
    int? candidateFragmentId,
    required String decision,
    String? note,
  }) async {
    if (_isDecisionSubmitting) {
      return null;
    }

    _isDecisionSubmitting = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _expertReviewRepository.submitDecision(
        fragmentId,
        candidateId: candidateId,
        candidateFragmentId: candidateFragmentId,
        decision: decision,
        note: note,
      );
      resetSiteScopedState(notify: false);
      notifyListeners();
      return result;
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to save this expert decision.',
      );
      notifyListeners();
      return null;
    } finally {
      _isDecisionSubmitting = false;
      notifyListeners();
    }
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void resetSiteScopedState({bool notify = true}) {
    _dashboardData = null;
    _queueData = null;
    _queueQuery = const ExpertQueueQuery();
    _activityData = null;
    _activityQuery = const ExpertActivityQuery();
    _caseReviewData = null;
    _caseReviewFragmentId = null;
    _matchExplorerData = null;
    _matchExplorerFragmentId = null;
    _matchExplorerQuery = const ExpertMatchExplorerQuery();
    _comparisonData = null;
    _comparisonKey = null;
    _isBrokenEdgeReviewSubmitting = false;
    _errorMessage = null;

    if (notify) {
      notifyListeners();
    }
  }

  void _mergeBrokenEdgeReviewResult(
    int fragmentId,
    Map<String, dynamic> result,
  ) {
    if (_caseReviewFragmentId != fragmentId || _caseReviewData == null) {
      return;
    }

    final brokenEdges = ExpertJson.asMap(_caseReviewData!['broken_edges']);
    final candidates = ExpertJson.asList(
      brokenEdges['candidates'],
    ).map(ExpertJson.asMap).toList(growable: true);
    final updatedCandidate = ExpertJson.asMap(result['candidate']);
    final updatedId = ExpertJson.asInt(updatedCandidate['id']);
    final index = candidates.indexWhere(
      (candidate) => ExpertJson.asInt(candidate['id']) == updatedId,
    );
    if (index >= 0) {
      candidates[index] = updatedCandidate;
    }

    _caseReviewData = {
      ..._caseReviewData!,
      'broken_edges': {
        ...brokenEdges,
        'summary': result['summary'] ?? brokenEdges['summary'],
        'candidates': candidates,
      },
    };
  }

  static String _comparisonCacheKey(
    int fragmentId, {
    int? candidateId,
    int? candidateFragmentId,
  }) {
    return '$fragmentId|${candidateId ?? ''}|${candidateFragmentId ?? ''}';
  }
}
