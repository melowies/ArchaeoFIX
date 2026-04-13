import 'dart:io';

import '../models/field_staff_models.dart';
import '../services/field_staff_service.dart';

class FieldStaffRepository {
  FieldStaffRepository({required FieldStaffService fieldStaffService})
    : _fieldStaffService = fieldStaffService;

  final FieldStaffService _fieldStaffService;

  Future<FieldHomeData> fetchHome() {
    return _fieldStaffService.fetchHome();
  }

  Future<AssignedUnitsData> fetchAssignedUnits() {
    return _fieldStaffService.fetchAssignedUnits();
  }

  Future<LocationOptionsData> fetchLocationOptions() {
    return _fieldStaffService.fetchLocationOptions();
  }

  Future<ResolvedQrLocationData> resolveQr(String qrValue) {
    return _fieldStaffService.resolveQr(qrValue);
  }

  Future<FieldFragmentsData> fetchMyFragments({
    String? search,
    String? status,
  }) {
    return _fieldStaffService.fetchMyFragments(search: search, status: status);
  }

  Future<FieldFragmentDetailData> createFragment({
    required FieldFragmentDraft draft,
    required String workflowAction,
  }) {
    return _fieldStaffService.createFragment(
      draft: draft,
      workflowAction: workflowAction,
    );
  }

  Future<FieldFragmentDetailData> fetchFragmentDetail(int fragmentId) {
    return _fieldStaffService.fetchFragmentDetail(fragmentId);
  }

  Future<FieldFragmentDetailData> updateLocation({
    required int fragmentId,
    required int unitId,
    required int contextLocusId,
    required int findSpotId,
    required String captureSource,
    String? qrValue,
  }) {
    return _fieldStaffService.updateLocation(
      fragmentId: fragmentId,
      unitId: unitId,
      contextLocusId: contextLocusId,
      findSpotId: findSpotId,
      captureSource: captureSource,
      qrValue: qrValue,
    );
  }

  Future<FieldFragmentDetailData> updateBasicInfo({
    required int fragmentId,
    required String label,
    required String fragmentPart,
  }) {
    return _fieldStaffService.updateBasicInfo(
      fragmentId: fragmentId,
      label: label,
      fragmentPart: fragmentPart,
    );
  }

  Future<FieldFragmentDetailData> updateFieldNote({
    required int fragmentId,
    required String fieldNote,
  }) {
    return _fieldStaffService.updateFieldNote(
      fragmentId: fragmentId,
      fieldNote: fieldNote,
    );
  }

  Future<FieldFragmentDetailData> addPhoto({
    required int fragmentId,
    required File file,
    String? caption,
  }) {
    return _fieldStaffService.addPhoto(
      fragmentId: fragmentId,
      file: file,
      caption: caption,
    );
  }

  Future<FieldFragmentDetailData> deletePhoto({
    required int fragmentId,
    required int photoId,
  }) {
    return _fieldStaffService.deletePhoto(
      fragmentId: fragmentId,
      photoId: photoId,
    );
  }

  Future<FieldFragmentDetailData> reorderPhotos({
    required int fragmentId,
    required List<int> photoIds,
  }) {
    return _fieldStaffService.reorderPhotos(
      fragmentId: fragmentId,
      photoIds: photoIds,
    );
  }

  Future<FieldFragmentDetailData> submitForReview(int fragmentId) {
    return _fieldStaffService.submitForReview(fragmentId);
  }

  Future<FieldFragmentDetailData> saveDraft(int fragmentId) {
    return _fieldStaffService.saveDraft(fragmentId);
  }

  Future<void> deleteDraft(int fragmentId) {
    return _fieldStaffService.deleteDraft(fragmentId);
  }

  Future<FieldEditMenuSummary> fetchEditMenuSummary(int fragmentId) {
    return _fieldStaffService.fetchEditMenuSummary(fragmentId);
  }
}
