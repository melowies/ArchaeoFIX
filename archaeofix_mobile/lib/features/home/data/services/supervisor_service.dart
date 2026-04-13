import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';

import '../../../../core/constants/api_endpoints.dart';
import '../../../../shared/models/unit_geometry.dart';
import '../../../auth/data/models/user_model.dart';
import '../models/supervisor_models.dart';

class SupervisorService {
  SupervisorService(this._dio);

  final Dio _dio;

  Future<SupervisorDashboardData> fetchDashboard() async {
    final response = await _dio.get(ApiEndpoints.supervisorDashboard);
    return SupervisorDashboardData.fromJson(_map(response.data));
  }

  Future<SupervisorMembershipDirectory> fetchMemberships() async {
    final response = await _dio.get(ApiEndpoints.siteMemberships);
    return SupervisorMembershipDirectory.fromJson(_map(response.data));
  }

  Future<User> switchSite(int membershipId) async {
    final response = await _dio.post(
      ApiEndpoints.siteSwitch,
      data: {'membership_id': membershipId},
    );
    return User.fromJson(_map(response.data));
  }

  Future<TeamDirectoryData> fetchTeam() async {
    final response = await _dio.get(ApiEndpoints.currentSiteTeam);
    return TeamDirectoryData.fromJson(_map(response.data));
  }

  Future<InvitationDirectoryData> fetchInvitations() async {
    final response = await _dio.get(ApiEndpoints.currentSiteInvitations);
    return InvitationDirectoryData.fromJson(_map(response.data));
  }

  Future<SiteInvitationSummary> createInvitation({
    required String email,
    required String role,
    String? message,
  }) async {
    final response = await _dio.post(
      ApiEndpoints.currentSiteInvitations,
      data: {
        'email': email,
        'role': role,
        if (message != null && message.trim().isNotEmpty) 'message': message,
      },
    );
    return SiteInvitationSummary.fromJson(_map(response.data));
  }

  Future<TeamMemberSummary> fetchTeamMemberDetail(int membershipId) async {
    final response = await _dio.get(
      ApiEndpoints.currentSiteTeamDetail(membershipId),
    );
    return TeamMemberSummary.fromJson(_map(_map(response.data)['membership']));
  }

  Future<TeamMemberSummary> updateTeamMember(
    int membershipId, {
    String? role,
    String? assignmentLabel,
    String? summary,
    String? responsibilitiesNotes,
  }) async {
    final payload = <String, dynamic>{};
    if (role != null) {
      payload['role'] = role;
    }
    if (assignmentLabel != null) {
      payload['assignment_label'] = assignmentLabel;
    }
    if (summary != null) {
      payload['summary'] = summary;
    }
    if (responsibilitiesNotes != null) {
      payload['responsibilities_notes'] = responsibilitiesNotes;
    }

    final response = await _dio.patch(
      ApiEndpoints.currentSiteTeamDetail(membershipId),
      data: payload,
    );
    return TeamMemberSummary.fromJson(_map(_map(response.data)['membership']));
  }

  Future<UnitDirectoryData> fetchUnits() async {
    final response = await _dio.get(ApiEndpoints.currentSiteUnits);
    return UnitDirectoryData.fromJson(_map(response.data));
  }

  Future<UnitSummaryItem> createUnit({
    required String unitCode,
    required String title,
    required int teamId,
    required String sector,
    required String trench,
    required String layer,
    required String contextCode,
    required UnitGeometry geometry,
    String? description,
    String? status,
  }) async {
    final normalizedDescription = description?.trim();
    final normalizedStatus = status?.trim();

    final response = await _dio.post(
      ApiEndpoints.currentSiteUnits,
      data: {
        'unit_code': unitCode,
        'title': title,
        'team_id': teamId,
        'sector': sector,
        'trench': trench,
        'layer': layer,
        'context_code': contextCode,
        ...geometry.toRequestPayload(),
        if (normalizedDescription != null && normalizedDescription.isNotEmpty)
          'description': normalizedDescription,
        if (normalizedStatus != null && normalizedStatus.isNotEmpty)
          'status': normalizedStatus,
      },
    );
    return UnitSummaryItem.fromJson(_map(_map(response.data)['unit']));
  }

  Future<UnitDetailData> fetchUnitDetail(int unitId) async {
    final response = await _dio.get(ApiEndpoints.currentSiteUnitDetail(unitId));
    return UnitDetailData.fromJson(_map(response.data));
  }

  Future<UnitDetailData> updateUnit(
    int unitId, {
    String? unitCode,
    String? sector,
    String? trench,
    String? layer,
    String? contextCode,
    String? qrValue,
    String? title,
    String? description,
    String? status,
    UnitGeometry? geometry,
  }) async {
    final payload = <String, dynamic>{};
    if (unitCode != null) {
      payload['unit_code'] = unitCode;
    }
    if (sector != null) {
      payload['sector'] = sector;
    }
    if (trench != null) {
      payload['trench'] = trench;
    }
    if (layer != null) {
      payload['layer'] = layer;
    }
    if (contextCode != null) {
      payload['context_code'] = contextCode;
    }
    if (qrValue != null) {
      payload['qr_value'] = qrValue;
    }
    if (title != null) {
      payload['title'] = title;
    }
    if (description != null) {
      payload['description'] = description;
    }
    if (status != null) {
      payload['status'] = status;
    }
    if (geometry != null) {
      payload.addAll(geometry.toRequestPayload());
    }

    final response = await _dio.patch(
      ApiEndpoints.currentSiteUnitDetail(unitId),
      data: payload,
    );
    return UnitDetailData.fromJson(_map(response.data));
  }

  Future<UnitDetailData> assignUnitMembers(
    int unitId,
    List<int> membershipIds,
  ) async {
    final response = await _dio.post(
      ApiEndpoints.currentSiteUnitAssignMembers(unitId),
      data: {'membership_ids': membershipIds},
    );
    return UnitDetailData.fromJson(_map(response.data));
  }

  Future<UnitDetailData> unassignUnitMember(
    int unitId,
    int membershipId,
  ) async {
    final response = await _dio.post(
      ApiEndpoints.currentSiteUnitUnassignMember(unitId),
      data: {'membership_id': membershipId},
    );
    return UnitDetailData.fromJson(_map(response.data));
  }

  Future<SiteSettingsData> fetchSettings() async {
    final response = await _dio.get(ApiEndpoints.currentSiteSettings);
    return SiteSettingsData.fromJson(_map(response.data));
  }

  Future<SiteSettingsData> uploadPermit({
    required String permitNumber,
    required DateTime permitStartDate,
    required DateTime permitEndDate,
    required PlatformFile file,
  }) async {
    final response = await _dio.post(
      ApiEndpoints.currentSitePermitUpload,
      data: FormData.fromMap({
        'permit_number': permitNumber,
        'permit_start_date': _formatDate(permitStartDate),
        'permit_end_date': _formatDate(permitEndDate),
        'permit_file': await _multipartFile(file),
      }),
    );
    return SiteSettingsData.fromJson(_map(response.data));
  }

  Future<PermitRenewalMutationResult> requestPermitRenewal({
    required String note,
    PlatformFile? supportingFile,
  }) async {
    final payload = <String, dynamic>{'note': note};
    if (supportingFile != null) {
      payload['supporting_file'] = await _multipartFile(supportingFile);
    }

    final response = await _dio.post(
      ApiEndpoints.currentSitePermitRenewRequest,
      data: FormData.fromMap(payload),
    );
    return PermitRenewalMutationResult.fromJson(_map(response.data));
  }

  Future<MultipartFile> _multipartFile(PlatformFile file) async {
    final path = file.path;
    if (path != null && path.isNotEmpty) {
      return MultipartFile.fromFile(path, filename: file.name);
    }

    final bytes = file.bytes;
    if (bytes != null) {
      return MultipartFile.fromBytes(bytes, filename: file.name);
    }

    throw ArgumentError('The selected file is not available.');
  }

  static String _formatDate(DateTime value) {
    final localValue = value.toLocal();
    return '${localValue.year.toString().padLeft(4, '0')}-${localValue.month.toString().padLeft(2, '0')}-${localValue.day.toString().padLeft(2, '0')}';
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
