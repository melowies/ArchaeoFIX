import 'dart:io';

import 'package:dio/dio.dart';

import '../../../../core/constants/api_endpoints.dart';
import '../models/field_staff_models.dart';

class FieldStaffService {
  FieldStaffService(this._dio);

  final Dio _dio;

  Future<FieldHomeData> fetchHome() async {
    final response = await _dio.get(ApiEndpoints.fieldHome);
    return FieldHomeData.fromJson(_map(response.data));
  }

  Future<AssignedUnitsData> fetchAssignedUnits() async {
    final response = await _dio.get(ApiEndpoints.currentSiteAssignedUnits);
    return AssignedUnitsData.fromJson(_map(response.data));
  }

  Future<LocationOptionsData> fetchLocationOptions() async {
    final response = await _dio.get(ApiEndpoints.currentSiteLocationOptions);
    return LocationOptionsData.fromJson(_map(response.data));
  }

  Future<ResolvedQrLocationData> resolveQr(String qrValue) async {
    final response = await _dio.post(
      ApiEndpoints.currentSiteQrResolve,
      data: {'qr_value': qrValue},
    );
    return ResolvedQrLocationData.fromJson(_map(response.data));
  }

  Future<FieldFragmentsData> fetchMyFragments({
    String? search,
    String? status,
  }) async {
    final response = await _dio.get(
      ApiEndpoints.currentSiteMyFragments,
      queryParameters: {
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        if (status != null && status.trim().isNotEmpty) 'status': status.trim(),
      },
    );
    return FieldFragmentsData.fromJson(_map(response.data));
  }

  Future<FieldFragmentDetailData> createFragment({
    required FieldFragmentDraft draft,
    required String workflowAction,
  }) async {
    final formData = FormData();
    formData.fields.addAll([
      MapEntry('work_unit_id', '${draft.unit!.id}'),
      MapEntry('context_locus_id', '${draft.contextLocus!.id}'),
      MapEntry('find_spot_id', '${draft.findSpot!.id}'),
      if (draft.captureSource == 'QR' &&
          (draft.qrValue?.trim().isNotEmpty ?? false))
        MapEntry('qr_value', draft.qrValue!.trim()),
      MapEntry('capture_source', draft.captureSource),
      MapEntry('label', draft.label.trim()),
      MapEntry('fragment_part', draft.fragmentPart),
      MapEntry('field_note', draft.fieldNote.trim()),
      MapEntry('workflow_action', workflowAction),
    ]);
    for (final photo in draft.photos) {
      formData.fields.add(MapEntry('photo_labels', photo.label));
      formData.files.add(
        MapEntry(
          'photos',
          await MultipartFile.fromFile(
            photo.file.path,
            filename: photo.file.path.split(RegExp(r'[\\/]')).last,
          ),
        ),
      );
    }

    final response = await _dio.post(
      ApiEndpoints.currentSiteMyFragments,
      data: formData,
    );
    return FieldFragmentDetailData.fromJson(_map(response.data));
  }

  Future<FieldFragmentDetailData> fetchFragmentDetail(int fragmentId) async {
    final response = await _dio.get(
      ApiEndpoints.currentSiteFragmentDetail(fragmentId),
    );
    return FieldFragmentDetailData.fromJson(_map(response.data));
  }

  Future<FieldFragmentDetailData> updateLocation({
    required int fragmentId,
    required int unitId,
    required int contextLocusId,
    required int findSpotId,
    required String captureSource,
    String? qrValue,
  }) async {
    final response = await _dio.patch(
      ApiEndpoints.currentSiteFragmentLocation(fragmentId),
      data: {
        'work_unit_id': unitId,
        'context_locus_id': contextLocusId,
        'find_spot_id': findSpotId,
        'capture_source': captureSource,
        if (captureSource == 'QR' &&
            qrValue != null &&
            qrValue.trim().isNotEmpty)
          'qr_value': qrValue.trim(),
      },
    );
    return FieldFragmentDetailData.fromJson(_map(response.data));
  }

  Future<FieldFragmentDetailData> updateBasicInfo({
    required int fragmentId,
    required String label,
    required String fragmentPart,
  }) async {
    final response = await _dio.patch(
      ApiEndpoints.currentSiteFragmentBasicInfo(fragmentId),
      data: {'label': label.trim(), 'fragment_part': fragmentPart},
    );
    return FieldFragmentDetailData.fromJson(_map(response.data));
  }

  Future<FieldFragmentDetailData> updateFieldNote({
    required int fragmentId,
    required String fieldNote,
  }) async {
    final response = await _dio.patch(
      ApiEndpoints.currentSiteFragmentFieldNote(fragmentId),
      data: {'field_note': fieldNote.trim()},
    );
    return FieldFragmentDetailData.fromJson(_map(response.data));
  }

  Future<FieldFragmentDetailData> addPhoto({
    required int fragmentId,
    required File file,
    String? caption,
  }) async {
    final formData = FormData.fromMap({
      'file_path': await MultipartFile.fromFile(
        file.path,
        filename: file.path.split(RegExp(r'[\\/]')).last,
      ),
      if (caption != null && caption.trim().isNotEmpty)
        'caption': caption.trim(),
    });
    final response = await _dio.post(
      ApiEndpoints.currentSiteFragmentPhotos(fragmentId),
      data: formData,
    );
    return FieldFragmentDetailData.fromJson(
      _map(_map(response.data)['fragment']),
    );
  }

  Future<FieldFragmentDetailData> deletePhoto({
    required int fragmentId,
    required int photoId,
  }) async {
    final response = await _dio.delete(
      ApiEndpoints.currentSiteFragmentPhotoDetail(fragmentId, photoId),
    );
    return FieldFragmentDetailData.fromJson(_map(response.data));
  }

  Future<FieldFragmentDetailData> reorderPhotos({
    required int fragmentId,
    required List<int> photoIds,
  }) async {
    final response = await _dio.post(
      ApiEndpoints.currentSiteFragmentPhotoReorder(fragmentId),
      data: {'photo_ids': photoIds},
    );
    return FieldFragmentDetailData.fromJson(_map(response.data));
  }

  Future<FieldFragmentDetailData> submitForReview(int fragmentId) async {
    final response = await _dio.post(
      ApiEndpoints.currentSiteFragmentSubmitForReview(fragmentId),
    );
    return FieldFragmentDetailData.fromJson(_map(response.data));
  }

  Future<FieldFragmentDetailData> saveDraft(int fragmentId) async {
    final response = await _dio.post(
      ApiEndpoints.currentSiteFragmentSaveDraft(fragmentId),
    );
    return FieldFragmentDetailData.fromJson(_map(response.data));
  }

  Future<void> deleteDraft(int fragmentId) async {
    await _dio.delete(ApiEndpoints.currentSiteFragmentDetail(fragmentId));
  }

  Future<FieldEditMenuSummary> fetchEditMenuSummary(int fragmentId) async {
    final response = await _dio.get(
      ApiEndpoints.currentSiteFragmentEditMenuSummary(fragmentId),
    );
    return FieldEditMenuSummary.fromJson(_map(response.data));
  }

  static Map<String, dynamic> _map(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return const <String, dynamic>{};
  }
}
