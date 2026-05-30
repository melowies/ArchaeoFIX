import 'package:file_picker/file_picker.dart';

import '../../../../shared/models/unit_geometry.dart';
import '../../../auth/data/models/user_model.dart';
import '../models/supervisor_models.dart';
import '../services/supervisor_service.dart';

class SupervisorRepository {
  SupervisorRepository({required SupervisorService supervisorService})
    : _supervisorService = supervisorService;

  final SupervisorService _supervisorService;

  Future<SupervisorDashboardData> fetchDashboard() {
    return _supervisorService.fetchDashboard();
  }

  Future<SupervisorMembershipDirectory> fetchMemberships() {
    return _supervisorService.fetchMemberships();
  }

  Future<User> switchSite(int membershipId) {
    return _supervisorService.switchSite(membershipId);
  }

  Future<TeamDirectoryData> fetchTeam() {
    return _supervisorService.fetchTeam();
  }

  Future<InvitationDirectoryData> fetchInvitations() {
    return _supervisorService.fetchInvitations();
  }

  Future<SiteInvitationSummary> createInvitation({
    required String email,
    required String role,
    String? message,
  }) {
    return _supervisorService.createInvitation(
      email: email,
      role: role,
      message: message,
    );
  }

  Future<TeamMemberDetailData> fetchTeamMemberDetail(int membershipId) {
    return _supervisorService.fetchTeamMemberDetail(membershipId);
  }

  Future<TeamMemberDetailData> updateTeamMember(
    int membershipId, {
    String? role,
    String? assignmentLabel,
    String? summary,
    String? responsibilitiesNotes,
  }) {
    return _supervisorService.updateTeamMember(
      membershipId,
      role: role,
      assignmentLabel: assignmentLabel,
      summary: summary,
      responsibilitiesNotes: responsibilitiesNotes,
    );
  }

  Future<UnitDirectoryData> fetchUnits() {
    return _supervisorService.fetchUnits();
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
  }) {
    return _supervisorService.createUnit(
      unitCode: unitCode,
      title: title,
      teamId: teamId,
      sector: sector,
      trench: trench,
      layer: layer,
      contextCode: contextCode,
      geometry: geometry,
      description: description,
      status: status,
    );
  }

  Future<UnitDetailData> fetchUnitDetail(int unitId) {
    return _supervisorService.fetchUnitDetail(unitId);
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
  }) {
    return _supervisorService.updateUnit(
      unitId,
      unitCode: unitCode,
      sector: sector,
      trench: trench,
      layer: layer,
      contextCode: contextCode,
      qrValue: qrValue,
      title: title,
      description: description,
      status: status,
      geometry: geometry,
    );
  }

  Future<UnitDetailData> assignUnitMembers(
    int unitId,
    List<int> membershipIds,
  ) {
    return _supervisorService.assignUnitMembers(unitId, membershipIds);
  }

  Future<UnitDetailData> unassignUnitMember(int unitId, int membershipId) {
    return _supervisorService.unassignUnitMember(unitId, membershipId);
  }

  Future<SiteSettingsData> fetchSettings() {
    return _supervisorService.fetchSettings();
  }

  Future<SiteSettingsData> uploadPermit({
    required String permitNumber,
    required DateTime permitStartDate,
    required DateTime permitEndDate,
    required PlatformFile file,
  }) {
    return _supervisorService.uploadPermit(
      permitNumber: permitNumber,
      permitStartDate: permitStartDate,
      permitEndDate: permitEndDate,
      file: file,
    );
  }

  Future<PermitRenewalMutationResult> requestPermitRenewal({
    required String note,
    PlatformFile? supportingFile,
  }) {
    return _supervisorService.requestPermitRenewal(
      note: note,
      supportingFile: supportingFile,
    );
  }
}
