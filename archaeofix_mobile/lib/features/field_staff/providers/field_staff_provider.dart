import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/utils/error_parser.dart';
import '../data/models/field_staff_models.dart';
import '../data/repositories/field_staff_repository.dart';

class FieldStaffProvider extends ChangeNotifier {
  FieldStaffProvider({required FieldStaffRepository fieldStaffRepository})
    : _fieldStaffRepository = fieldStaffRepository;

  final FieldStaffRepository _fieldStaffRepository;

  FieldHomeData? _homeData;
  AssignedUnitsData? _assignedUnitsData;
  FieldFragmentsData? _myFragmentsData;
  LocationOptionsData? _locationOptionsData;
  final Map<int, FieldFragmentDetailData> _fragmentDetails = {};

  bool _isHomeLoading = false;
  bool _isAssignedUnitsLoading = false;
  bool _isFragmentsLoading = false;
  bool _isLocationOptionsLoading = false;
  bool _isMutating = false;
  String? _errorMessage;
  String _currentSearch = '';
  String _currentStatusFilter = '';

  FieldHomeData? get homeData => _homeData;
  AssignedUnitsData? get assignedUnitsData => _assignedUnitsData;
  FieldFragmentsData? get myFragmentsData => _myFragmentsData;
  LocationOptionsData? get locationOptionsData => _locationOptionsData;
  bool get isHomeLoading => _isHomeLoading;
  bool get isAssignedUnitsLoading => _isAssignedUnitsLoading;
  bool get isFragmentsLoading => _isFragmentsLoading;
  bool get isLocationOptionsLoading => _isLocationOptionsLoading;
  bool get isMutating => _isMutating;
  String? get errorMessage => _errorMessage;
  String get currentSearch => _currentSearch;
  String get currentStatusFilter => _currentStatusFilter;

  FieldFragmentDetailData? fragmentDetail(int fragmentId) {
    return _fragmentDetails[fragmentId];
  }

  Future<void> loadHome({bool forceRefresh = false}) async {
    if (_isHomeLoading || (_homeData != null && !forceRefresh)) {
      return;
    }

    _isHomeLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _homeData = await _fieldStaffRepository.fetchHome();
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to load the field staff home screen.',
      );
    } finally {
      _isHomeLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadAssignedUnits({bool forceRefresh = false}) async {
    if (_isAssignedUnitsLoading ||
        (_assignedUnitsData != null && !forceRefresh)) {
      return;
    }

    _isAssignedUnitsLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _assignedUnitsData = await _fieldStaffRepository.fetchAssignedUnits();
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to load assigned units.',
      );
    } finally {
      _isAssignedUnitsLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadMyFragments({
    bool forceRefresh = false,
    String? search,
    String? status,
  }) async {
    if (_isFragmentsLoading) {
      return;
    }

    final nextSearch = search ?? _currentSearch;
    final nextStatus = status ?? _currentStatusFilter;
    final sameQuery =
        nextSearch == _currentSearch && nextStatus == _currentStatusFilter;

    if (_myFragmentsData != null && !forceRefresh && sameQuery) {
      return;
    }

    _isFragmentsLoading = true;
    _errorMessage = null;
    _currentSearch = nextSearch;
    _currentStatusFilter = nextStatus;
    notifyListeners();

    try {
      _myFragmentsData = await _fieldStaffRepository.fetchMyFragments(
        search: nextSearch,
        status: nextStatus,
      );
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to load your fragment records.',
      );
    } finally {
      _isFragmentsLoading = false;
      notifyListeners();
    }
  }

  Future<LocationOptionsData?> loadLocationOptions({
    bool forceRefresh = false,
  }) async {
    if (_isLocationOptionsLoading) {
      return _locationOptionsData;
    }
    if (_locationOptionsData != null && !forceRefresh) {
      return _locationOptionsData;
    }

    _isLocationOptionsLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _locationOptionsData = await _fieldStaffRepository.fetchLocationOptions();
      return _locationOptionsData;
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to load location options.',
      );
      return null;
    } finally {
      _isLocationOptionsLoading = false;
      notifyListeners();
    }
  }

  Future<ResolvedQrLocationData?> resolveQr(String qrValue) async {
    _errorMessage = null;
    notifyListeners();

    try {
      return await _fieldStaffRepository.resolveQr(qrValue);
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to resolve the QR code.',
      );
      notifyListeners();
      return null;
    }
  }

  Future<FieldFragmentDetailData?> fetchFragmentDetail(
    int fragmentId, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _fragmentDetails.containsKey(fragmentId)) {
      return _fragmentDetails[fragmentId];
    }

    _errorMessage = null;
    notifyListeners();

    try {
      final detail = await _fieldStaffRepository.fetchFragmentDetail(
        fragmentId,
      );
      _fragmentDetails[fragmentId] = detail;
      notifyListeners();
      return detail;
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to load fragment details.',
      );
      notifyListeners();
      return null;
    }
  }

  Future<FieldEditMenuSummary?> fetchEditMenuSummary(int fragmentId) async {
    _errorMessage = null;
    notifyListeners();

    try {
      return await _fieldStaffRepository.fetchEditMenuSummary(fragmentId);
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to load edit options.',
      );
      notifyListeners();
      return null;
    }
  }

  Future<FieldFragmentDetailData?> createFragment({
    required FieldFragmentDraft draft,
    required String workflowAction,
  }) {
    return _runMutation(
      () => _fieldStaffRepository.createFragment(
        draft: draft,
        workflowAction: workflowAction,
      ),
    );
  }

  Future<FieldFragmentDetailData?> updateLocation({
    required int fragmentId,
    required int unitId,
    required int contextLocusId,
    required int findSpotId,
    required String captureSource,
    String? qrValue,
  }) {
    return _runMutation(
      () => _fieldStaffRepository.updateLocation(
        fragmentId: fragmentId,
        unitId: unitId,
        contextLocusId: contextLocusId,
        findSpotId: findSpotId,
        captureSource: captureSource,
        qrValue: qrValue,
      ),
      fragmentId: fragmentId,
    );
  }

  Future<FieldFragmentDetailData?> updateBasicInfo({
    required int fragmentId,
    required String label,
    required String fragmentPart,
  }) {
    return _runMutation(
      () => _fieldStaffRepository.updateBasicInfo(
        fragmentId: fragmentId,
        label: label,
        fragmentPart: fragmentPart,
      ),
      fragmentId: fragmentId,
    );
  }

  Future<FieldFragmentDetailData?> updateFieldNote({
    required int fragmentId,
    required String fieldNote,
  }) {
    return _runMutation(
      () => _fieldStaffRepository.updateFieldNote(
        fragmentId: fragmentId,
        fieldNote: fieldNote,
      ),
      fragmentId: fragmentId,
    );
  }

  Future<FieldFragmentDetailData?> addPhoto({
    required int fragmentId,
    required File file,
    String? caption,
  }) {
    return _runMutation(
      () => _fieldStaffRepository.addPhoto(
        fragmentId: fragmentId,
        file: file,
        caption: caption,
      ),
      fragmentId: fragmentId,
    );
  }

  Future<FieldFragmentDetailData?> deletePhoto({
    required int fragmentId,
    required int photoId,
  }) {
    return _runMutation(
      () => _fieldStaffRepository.deletePhoto(
        fragmentId: fragmentId,
        photoId: photoId,
      ),
      fragmentId: fragmentId,
    );
  }

  Future<FieldFragmentDetailData?> reorderPhotos({
    required int fragmentId,
    required List<int> photoIds,
  }) {
    return _runMutation(
      () => _fieldStaffRepository.reorderPhotos(
        fragmentId: fragmentId,
        photoIds: photoIds,
      ),
      fragmentId: fragmentId,
    );
  }

  Future<FieldFragmentDetailData?> submitForReview(int fragmentId) {
    return _runMutation(
      () => _fieldStaffRepository.submitForReview(fragmentId),
      fragmentId: fragmentId,
    );
  }

  Future<FieldFragmentDetailData?> saveDraft(int fragmentId) {
    return _runMutation(
      () => _fieldStaffRepository.saveDraft(fragmentId),
      fragmentId: fragmentId,
    );
  }

  Future<bool> deleteDraft(int fragmentId) async {
    if (_isMutating) {
      return false;
    }

    _isMutating = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _fieldStaffRepository.deleteDraft(fragmentId);
      _fragmentDetails.remove(fragmentId);
      await _refreshAfterMutation();
      return true;
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to delete this draft fragment.',
      );
      return false;
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  Future<FieldFragmentDetailData?> _runMutation(
    Future<FieldFragmentDetailData> Function() action, {
    int? fragmentId,
  }) async {
    if (_isMutating) {
      return null;
    }

    _isMutating = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final detail = await action();
      _fragmentDetails[detail.fragmentSummary.id] = detail;
      await _refreshAfterMutation();
      return detail;
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to save this fragment update.',
      );
      if (fragmentId != null) {
        await fetchFragmentDetail(fragmentId, forceRefresh: true);
      }
      return null;
    } finally {
      _isMutating = false;
      notifyListeners();
    }
  }

  Future<void> _refreshAfterMutation() async {
    await loadHome(forceRefresh: true);
    await loadMyFragments(forceRefresh: true);
    await loadAssignedUnits(forceRefresh: true);
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void resetSiteScopedState({bool notify = true}) {
    _homeData = null;
    _assignedUnitsData = null;
    _myFragmentsData = null;
    _locationOptionsData = null;
    _fragmentDetails.clear();
    _errorMessage = null;
    _currentSearch = '';
    _currentStatusFilter = '';

    if (notify) {
      notifyListeners();
    }
  }
}
