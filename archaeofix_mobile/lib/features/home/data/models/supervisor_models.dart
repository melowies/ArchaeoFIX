import '../../../../shared/models/unit_geometry.dart';

class SupervisorSite {
  const SupervisorSite({
    required this.id,
    required this.siteCode,
    required this.name,
    required this.status,
    required this.statusLabel,
    this.description = '',
    this.permitNumber = '',
    this.permitStartDate,
    this.permitEndDate,
    this.permitFileUrl,
    this.isPermitExpiringSoon = false,
  });

  final int id;
  final String siteCode;
  final String name;
  final String status;
  final String statusLabel;
  final String description;
  final String permitNumber;
  final DateTime? permitStartDate;
  final DateTime? permitEndDate;
  final String? permitFileUrl;
  final bool isPermitExpiringSoon;

  factory SupervisorSite.fromJson(Map<String, dynamic> json) {
    return SupervisorSite(
      id: _asInt(json['id']),
      siteCode: _asString(json['site_code']),
      name: _asString(json['name']),
      status: _asString(json['status']),
      statusLabel: _asString(json['status_label']),
      description: _asString(json['description']),
      permitNumber: _asString(json['permit_number']),
      permitStartDate: _asDateTime(json['permit_start_date']),
      permitEndDate: _asDateTime(json['permit_end_date']),
      permitFileUrl: _nullableString(json['permit_file_url']),
      isPermitExpiringSoon: _asBool(json['is_permit_expiring_soon']),
    );
  }
}

class SupervisorMembership {
  const SupervisorMembership({
    required this.id,
    required this.role,
    required this.roleLabel,
    required this.isSupervisor,
    required this.isActive,
    required this.assignmentLabel,
    required this.summary,
    required this.responsibilitiesNotes,
    required this.isCurrentSite,
    required this.canSwitchTo,
    required this.permitInfo,
    required this.site,
    this.switchBlockReason,
    this.assignedAt,
    this.activatedAt,
    this.deactivatedAt,
  });

  final int id;
  final String role;
  final String roleLabel;
  final bool isSupervisor;
  final bool isActive;
  final String assignmentLabel;
  final String summary;
  final String responsibilitiesNotes;
  final bool isCurrentSite;
  final bool canSwitchTo;
  final String permitInfo;
  final SupervisorSite site;
  final String? switchBlockReason;
  final DateTime? assignedAt;
  final DateTime? activatedAt;
  final DateTime? deactivatedAt;

  factory SupervisorMembership.fromJson(Map<String, dynamic> json) {
    return SupervisorMembership(
      id: _asInt(json['id']),
      role: _asString(json['role']),
      roleLabel: _asString(json['role_label']),
      isSupervisor: _asBool(json['is_supervisor']),
      isActive: _asBool(json['is_active']),
      assignmentLabel: _asString(json['assignment_label']),
      summary: _asString(json['summary']),
      responsibilitiesNotes: _asString(json['responsibilities_notes']),
      isCurrentSite: _asBool(json['is_current_site']),
      canSwitchTo: _asBool(json['can_switch_to']),
      permitInfo: _asString(json['permit_info']),
      site: SupervisorSite.fromJson(_asMap(json['site'])),
      switchBlockReason: _nullableString(json['switch_block_reason']),
      assignedAt: _asDateTime(json['assigned_at']),
      activatedAt: _asDateTime(json['activated_at']),
      deactivatedAt: _asDateTime(json['deactivated_at']),
    );
  }
}

class SupervisorMembershipDirectory {
  const SupervisorMembershipDirectory({
    required this.userEmail,
    required this.memberships,
    this.activeMembershipId,
  });

  final String userEmail;
  final int? activeMembershipId;
  final List<SupervisorMembership> memberships;

  factory SupervisorMembershipDirectory.fromJson(Map<String, dynamic> json) {
    return SupervisorMembershipDirectory(
      userEmail: _asString(json['user_email']),
      activeMembershipId: _nullableInt(json['active_membership_id']),
      memberships: _asList(json['memberships'])
          .map((item) => SupervisorMembership.fromJson(_asMap(item)))
          .toList(growable: false),
    );
  }
}

class SupervisorDashboardSnapshot {
  const SupervisorDashboardSnapshot({
    required this.teamMembers,
    required this.pendingInvitations,
    required this.acceptedInvitations,
    required this.expiredInvitations,
    required this.unitsTotal,
    required this.activeUnits,
    required this.inReviewUnits,
    required this.archivedUnits,
    required this.assignedUnits,
    required this.fieldStaff,
    required this.expertArchaeologists,
    required this.supervisors,
  });

  final int teamMembers;
  final int pendingInvitations;
  final int acceptedInvitations;
  final int expiredInvitations;
  final int unitsTotal;
  final int activeUnits;
  final int inReviewUnits;
  final int archivedUnits;
  final int assignedUnits;
  final int fieldStaff;
  final int expertArchaeologists;
  final int supervisors;

  factory SupervisorDashboardSnapshot.fromJson(Map<String, dynamic> json) {
    return SupervisorDashboardSnapshot(
      teamMembers: _asInt(json['team_members']),
      pendingInvitations: _asInt(json['pending_invitations']),
      acceptedInvitations: _asInt(json['accepted_invitations']),
      expiredInvitations: _asInt(json['expired_invitations']),
      unitsTotal: _asInt(json['units_total']),
      activeUnits: _asInt(json['active_units']),
      inReviewUnits: _asInt(json['in_review_units']),
      archivedUnits: _asInt(json['archived_units']),
      assignedUnits: _asInt(json['assigned_units']),
      fieldStaff: _asInt(json['field_staff']),
      expertArchaeologists: _asInt(json['expert_archaeologists']),
      supervisors: _asInt(json['supervisors']),
    );
  }
}

class PermitRenewalRequestInfo {
  const PermitRenewalRequestInfo({
    required this.id,
    required this.status,
    required this.statusLabel,
    required this.note,
    required this.requestedBy,
    this.createdAt,
    this.supportingFileUrl,
  });

  final int id;
  final String status;
  final String statusLabel;
  final String note;
  final String requestedBy;
  final DateTime? createdAt;
  final String? supportingFileUrl;

  factory PermitRenewalRequestInfo.fromJson(Map<String, dynamic> json) {
    return PermitRenewalRequestInfo(
      id: _asInt(json['id']),
      status: _asString(json['status']),
      statusLabel: _asString(json['status_label']),
      note: _asString(json['note']),
      requestedBy: _asString(json['requested_by']),
      createdAt: _asDateTime(json['created_at']),
      supportingFileUrl: _nullableString(json['supporting_file_url']),
    );
  }
}

class SupervisorPermitSummary {
  const SupervisorPermitSummary({
    required this.permitNumber,
    required this.status,
    required this.statusLabel,
    required this.isPermitExpiringSoon,
    this.permitStartDate,
    this.permitEndDate,
    this.permitFileUrl,
    this.latestRenewalRequest,
  });

  final String permitNumber;
  final String status;
  final String statusLabel;
  final bool isPermitExpiringSoon;
  final DateTime? permitStartDate;
  final DateTime? permitEndDate;
  final String? permitFileUrl;
  final PermitRenewalRequestInfo? latestRenewalRequest;

  factory SupervisorPermitSummary.fromJson(Map<String, dynamic> json) {
    final latestRenewalRequestJson = _asMap(json['latest_renewal_request']);
    return SupervisorPermitSummary(
      permitNumber: _asString(json['permit_number']),
      status: _asString(json['status']),
      statusLabel: _asString(json['status_label']),
      isPermitExpiringSoon: _asBool(json['is_permit_expiring_soon']),
      permitStartDate: _asDateTime(json['permit_start_date']),
      permitEndDate: _asDateTime(json['permit_end_date']),
      permitFileUrl: _nullableString(json['permit_file_url']),
      latestRenewalRequest: latestRenewalRequestJson.isEmpty
          ? null
          : PermitRenewalRequestInfo.fromJson(latestRenewalRequestJson),
    );
  }
}

class SupervisorDashboardData {
  const SupervisorDashboardData({
    required this.activeMembership,
    required this.activeSite,
    required this.permitSummary,
    required this.snapshot,
    required this.quickOverviewText,
  });

  final SupervisorMembership activeMembership;
  final SupervisorSite activeSite;
  final SupervisorPermitSummary permitSummary;
  final SupervisorDashboardSnapshot snapshot;
  final String quickOverviewText;

  factory SupervisorDashboardData.fromJson(Map<String, dynamic> json) {
    return SupervisorDashboardData(
      activeMembership: SupervisorMembership.fromJson(
        _asMap(json['active_membership']),
      ),
      activeSite: SupervisorSite.fromJson(_asMap(json['active_site'])),
      permitSummary: SupervisorPermitSummary.fromJson(
        _asMap(json['permit_summary']),
      ),
      snapshot: SupervisorDashboardSnapshot.fromJson(_asMap(json['snapshot'])),
      quickOverviewText: _asString(json['quick_overview_text']),
    );
  }
}

class SupervisorUserSummary {
  const SupervisorUserSummary({
    required this.id,
    required this.fullName,
    required this.email,
    required this.initials,
  });

  final String id;
  final String fullName;
  final String email;
  final String initials;

  factory SupervisorUserSummary.fromJson(Map<String, dynamic> json) {
    return SupervisorUserSummary(
      id: _asString(json['id']),
      fullName: _asString(json['full_name']),
      email: _asString(json['email']),
      initials: _asString(json['initials']),
    );
  }
}

class AssignedUnitSummary {
  const AssignedUnitSummary({
    required this.id,
    required this.unitCode,
    required this.title,
    required this.status,
    required this.statusLabel,
  });

  final int id;
  final String unitCode;
  final String title;
  final String status;
  final String statusLabel;

  factory AssignedUnitSummary.fromJson(Map<String, dynamic> json) {
    return AssignedUnitSummary(
      id: _asInt(json['id']),
      unitCode: _asString(json['unit_code']),
      title: _asString(json['title']),
      status: _asString(json['status']),
      statusLabel: _asString(json['status_label']),
    );
  }
}

class TeamMemberSummary {
  const TeamMemberSummary({
    required this.id,
    required this.user,
    required this.role,
    required this.roleLabel,
    required this.status,
    required this.statusLabel,
    required this.assignmentLabel,
    required this.summary,
    required this.responsibilitiesNotes,
    required this.assignedUnitsCount,
    required this.assignedUnits,
    this.assignedAt,
    this.activatedAt,
    this.invitedByEmail,
  });

  final int id;
  final SupervisorUserSummary user;
  final String role;
  final String roleLabel;
  final String status;
  final String statusLabel;
  final String assignmentLabel;
  final String summary;
  final String responsibilitiesNotes;
  final int assignedUnitsCount;
  final List<AssignedUnitSummary> assignedUnits;
  final DateTime? assignedAt;
  final DateTime? activatedAt;
  final String? invitedByEmail;

  bool get canEditRole => role.toLowerCase() != 'supervisor';

  factory TeamMemberSummary.fromJson(Map<String, dynamic> json) {
    return TeamMemberSummary(
      id: _asInt(json['id']),
      user: SupervisorUserSummary.fromJson(_asMap(json['user'])),
      role: _asString(json['role']),
      roleLabel: _asString(json['role_label']),
      status: _asString(json['status']),
      statusLabel: _asString(json['status_label']),
      assignmentLabel: _asString(json['assignment_label']),
      summary: _asString(json['summary']),
      responsibilitiesNotes: _asString(json['responsibilities_notes']),
      assignedUnitsCount: _asInt(json['assigned_units_count']),
      assignedUnits: _asList(json['assigned_units'])
          .map((item) => AssignedUnitSummary.fromJson(_asMap(item)))
          .toList(growable: false),
      assignedAt: _asDateTime(json['assigned_at']),
      activatedAt: _asDateTime(json['activated_at']),
      invitedByEmail: _nullableString(json['invited_by_email']),
    );
  }
}

class TeamSummaryCounts {
  const TeamSummaryCounts({
    required this.totalMembers,
    required this.supervisors,
    required this.fieldStaff,
    required this.expertArchaeologists,
  });

  final int totalMembers;
  final int supervisors;
  final int fieldStaff;
  final int expertArchaeologists;

  factory TeamSummaryCounts.fromJson(Map<String, dynamic> json) {
    return TeamSummaryCounts(
      totalMembers: _asInt(json['total_members']),
      supervisors: _asInt(json['supervisors']),
      fieldStaff: _asInt(json['field_staff']),
      expertArchaeologists: _asInt(json['expert_archaeologists']),
    );
  }
}

class TeamDirectoryData {
  const TeamDirectoryData({
    required this.site,
    required this.permissions,
    required this.summary,
    required this.members,
  });

  final SupervisorSite site;
  final SitePermissions permissions;
  final TeamSummaryCounts summary;
  final List<TeamMemberSummary> members;

  factory TeamDirectoryData.fromJson(Map<String, dynamic> json) {
    return TeamDirectoryData(
      site: SupervisorSite.fromJson(_asMap(json['site'])),
      permissions: SitePermissions.fromJson(_asMap(json['permissions'])),
      summary: TeamSummaryCounts.fromJson(_asMap(json['summary'])),
      members: _asList(json['members'])
          .map((item) => TeamMemberSummary.fromJson(_asMap(item)))
          .toList(growable: false),
    );
  }
}

class TeamMemberDetailData {
  const TeamMemberDetailData({
    required this.site,
    required this.membership,
    required this.permissions,
  });

  final SupervisorSite site;
  final TeamMemberSummary membership;
  final SitePermissions permissions;

  factory TeamMemberDetailData.fromJson(Map<String, dynamic> json) {
    return TeamMemberDetailData(
      site: SupervisorSite.fromJson(_asMap(json['site'])),
      membership: TeamMemberSummary.fromJson(_asMap(json['membership'])),
      permissions: SitePermissions.fromJson(_asMap(json['permissions'])),
    );
  }
}

class InvitationSummaryCounts {
  const InvitationSummaryCounts({
    required this.total,
    required this.pending,
    required this.accepted,
    required this.expired,
    required this.cancelled,
  });

  final int total;
  final int pending;
  final int accepted;
  final int expired;
  final int cancelled;

  factory InvitationSummaryCounts.fromJson(Map<String, dynamic> json) {
    return InvitationSummaryCounts(
      total: _asInt(json['total']),
      pending: _asInt(json['pending']),
      accepted: _asInt(json['accepted']),
      expired: _asInt(json['expired']),
      cancelled: _asInt(json['cancelled']),
    );
  }
}

class SiteInvitationSummary {
  const SiteInvitationSummary({
    required this.id,
    required this.email,
    required this.role,
    required this.roleLabel,
    required this.status,
    required this.statusLabel,
    this.teamName,
    this.message,
    this.invitedByEmail,
    this.acceptedByEmail,
    this.expiresAt,
    this.acceptedAt,
    this.createdAt,
  });

  final int id;
  final String email;
  final String role;
  final String roleLabel;
  final String status;
  final String statusLabel;
  final String? teamName;
  final String? message;
  final String? invitedByEmail;
  final String? acceptedByEmail;
  final DateTime? expiresAt;
  final DateTime? acceptedAt;
  final DateTime? createdAt;

  factory SiteInvitationSummary.fromJson(Map<String, dynamic> json) {
    return SiteInvitationSummary(
      id: _asInt(json['id']),
      email: _asString(json['email']),
      role: _asString(json['role']),
      roleLabel: _asString(json['role_label']),
      status: _asString(json['status']),
      statusLabel: _asString(json['status_label']),
      teamName: _nullableString(json['team_name']),
      message: _nullableString(json['message']),
      invitedByEmail: _nullableString(json['invited_by_email']),
      acceptedByEmail: _nullableString(json['accepted_by_email']),
      expiresAt: _asDateTime(json['expires_at']),
      acceptedAt: _asDateTime(json['accepted_at']),
      createdAt: _asDateTime(json['created_at']),
    );
  }
}

class InvitationDirectoryData {
  const InvitationDirectoryData({
    required this.site,
    required this.permissions,
    required this.summary,
    required this.invitations,
  });

  final SupervisorSite site;
  final SitePermissions permissions;
  final InvitationSummaryCounts summary;
  final List<SiteInvitationSummary> invitations;

  factory InvitationDirectoryData.fromJson(Map<String, dynamic> json) {
    return InvitationDirectoryData(
      site: SupervisorSite.fromJson(_asMap(json['site'])),
      permissions: SitePermissions.fromJson(_asMap(json['permissions'])),
      summary: InvitationSummaryCounts.fromJson(_asMap(json['summary'])),
      invitations: _asList(json['invitations'])
          .map((item) => SiteInvitationSummary.fromJson(_asMap(item)))
          .toList(growable: false),
    );
  }
}

class UnitSummaryCounts {
  const UnitSummaryCounts({
    required this.total,
    required this.active,
    required this.inReview,
    required this.archived,
    required this.assigned,
  });

  final int total;
  final int active;
  final int inReview;
  final int archived;
  final int assigned;

  factory UnitSummaryCounts.fromJson(Map<String, dynamic> json) {
    return UnitSummaryCounts(
      total: _asInt(json['total']),
      active: _asInt(json['active']),
      inReview: _asInt(json['in_review']),
      archived: _asInt(json['archived']),
      assigned: _asInt(json['assigned']),
    );
  }
}

class UnitSummaryItem {
  const UnitSummaryItem({
    required this.id,
    required this.unitCode,
    required this.title,
    required this.description,
    required this.status,
    required this.statusLabel,
    required this.teamName,
    required this.fragmentCount,
    required this.assignedMemberCount,
    required this.sector,
    required this.trench,
    required this.layer,
    required this.contextCode,
    required this.geometry,
    required String locationLabel,
  }) : _locationLabel = locationLabel;

  final int id;
  final String unitCode;
  final String title;
  final String description;
  final String status;
  final String statusLabel;
  final String teamName;
  final int fragmentCount;
  final int assignedMemberCount;
  final String sector;
  final String trench;
  final String layer;
  final String contextCode;
  final UnitGeometry geometry;
  final String _locationLabel;

  bool get hasMapGeometry => geometry.hasAnyGeometry;

  String get locationLabel {
    if (sector.isNotEmpty || trench.isNotEmpty || layer.isNotEmpty) {
      final sectorLabel = sector.isEmpty ? 'Unknown sector' : sector;
      final trenchLabel = trench.isEmpty ? 'Unknown trench' : trench;
      final layerLabel = layer.isEmpty ? 'Unknown layer' : layer;
      return '$sectorLabel | Trench $trenchLabel | Layer $layerLabel';
    }
    return _locationLabel;
  }

  factory UnitSummaryItem.fromJson(Map<String, dynamic> json) {
    return UnitSummaryItem(
      id: _asInt(json['id']),
      unitCode: _asString(json['unit_code']),
      title: _asString(json['title']),
      description: _asString(json['description']),
      status: _asString(json['status']),
      statusLabel: _asString(json['status_label']),
      teamName: _asString(json['team_name']),
      fragmentCount: _asInt(json['fragment_count']),
      assignedMemberCount: _asInt(json['assigned_member_count']),
      sector: _asString(json['sector']),
      trench: _asString(json['trench']),
      layer: _asString(json['layer']),
      contextCode: _asString(json['context_code']),
      geometry: UnitGeometry.fromJson(json),
      locationLabel: _asString(json['location_label']),
    );
  }
}

class UnitTeamOption {
  const UnitTeamOption({required this.id, required this.name});

  final int id;
  final String name;

  factory UnitTeamOption.fromJson(Map<String, dynamic> json) {
    return UnitTeamOption(
      id: _asInt(json['id']),
      name: _asString(json['name']),
    );
  }
}

class UnitDirectoryData {
  const UnitDirectoryData({
    required this.site,
    required this.permissions,
    required this.summary,
    required this.teams,
    required this.units,
  });

  final SupervisorSite site;
  final SitePermissions permissions;
  final UnitSummaryCounts summary;
  final List<UnitTeamOption> teams;
  final List<UnitSummaryItem> units;

  factory UnitDirectoryData.fromJson(Map<String, dynamic> json) {
    return UnitDirectoryData(
      site: SupervisorSite.fromJson(_asMap(json['site'])),
      permissions: SitePermissions.fromJson(_asMap(json['permissions'])),
      summary: UnitSummaryCounts.fromJson(_asMap(json['summary'])),
      teams: _asList(json['teams'])
          .map((item) => UnitTeamOption.fromJson(_asMap(item)))
          .toList(growable: false),
      units: _asList(json['units'])
          .map((item) => UnitSummaryItem.fromJson(_asMap(item)))
          .toList(growable: false),
    );
  }
}

class UnitAssignedTeamMember {
  const UnitAssignedTeamMember({
    required this.membershipId,
    required this.assignmentId,
    required this.assignmentRole,
    required this.assignmentRoleLabel,
    required this.assignmentNote,
    required this.user,
    required this.role,
    required this.roleLabel,
    this.assignedAt,
  });

  final int? membershipId;
  final int assignmentId;
  final String assignmentRole;
  final String assignmentRoleLabel;
  final String assignmentNote;
  final SupervisorUserSummary user;
  final String role;
  final String roleLabel;
  final DateTime? assignedAt;

  factory UnitAssignedTeamMember.fromJson(Map<String, dynamic> json) {
    return UnitAssignedTeamMember(
      membershipId: _nullableInt(json['membership_id']),
      assignmentId: _asInt(json['assignment_id']),
      assignmentRole: _asString(json['assignment_role']),
      assignmentRoleLabel: _asString(json['assignment_role_label']),
      assignmentNote: _asString(json['assignment_note']),
      user: SupervisorUserSummary.fromJson(_asMap(json['user'])),
      role: _asString(json['role']),
      roleLabel: _asString(json['role_label']),
      assignedAt: _asDateTime(json['assigned_at']),
    );
  }
}

class UnitAvailableMember {
  const UnitAvailableMember({
    required this.membershipId,
    required this.role,
    required this.roleLabel,
    required this.isAssignedHere,
    required this.user,
  });

  final int membershipId;
  final String role;
  final String roleLabel;
  final bool isAssignedHere;
  final SupervisorUserSummary user;

  factory UnitAvailableMember.fromJson(Map<String, dynamic> json) {
    return UnitAvailableMember(
      membershipId: _asInt(json['membership_id']),
      role: _asString(json['role']),
      roleLabel: _asString(json['role_label']),
      isAssignedHere: _asBool(json['is_assigned_here']),
      user: SupervisorUserSummary.fromJson(_asMap(json['user'])),
    );
  }
}

class FragmentActivitySummary {
  const FragmentActivitySummary({
    required this.id,
    required this.fragmentCode,
    required this.title,
    required this.status,
    required this.statusLabel,
    required this.createdBy,
    required this.summary,
    required this.detail,
    this.createdAt,
  });

  final int id;
  final String fragmentCode;
  final String title;
  final String status;
  final String statusLabel;
  final String createdBy;
  final String summary;
  final String detail;
  final DateTime? createdAt;

  factory FragmentActivitySummary.fromJson(Map<String, dynamic> json) {
    return FragmentActivitySummary(
      id: _asInt(json['id']),
      fragmentCode: _asString(json['fragment_code']),
      title: _asString(json['title']),
      status: _asString(json['status']),
      statusLabel: _asString(json['status_label']),
      createdBy: _asString(json['created_by']),
      summary: _asString(json['summary']),
      detail: _asString(json['detail']),
      createdAt: _asDateTime(json['created_at']),
    );
  }
}

class UnitDetailRecord {
  const UnitDetailRecord({
    required this.id,
    required this.unitCode,
    required this.title,
    required this.description,
    required this.status,
    required this.statusLabel,
    required this.teamName,
    required this.sector,
    required this.trench,
    required this.layer,
    required this.contextCode,
    required this.qrValue,
    required this.geometry,
    required this.fragmentCount,
    required this.assignedMemberCount,
    required this.assignedTeam,
    required this.recentFragments,
  });

  final int id;
  final String unitCode;
  final String title;
  final String description;
  final String status;
  final String statusLabel;
  final String teamName;
  final String sector;
  final String trench;
  final String layer;
  final String contextCode;
  final String qrValue;
  final UnitGeometry geometry;
  final int fragmentCount;
  final int assignedMemberCount;
  final List<UnitAssignedTeamMember> assignedTeam;
  final List<FragmentActivitySummary> recentFragments;

  bool get hasMapGeometry => geometry.hasAnyGeometry;

  factory UnitDetailRecord.fromJson(Map<String, dynamic> json) {
    return UnitDetailRecord(
      id: _asInt(json['id']),
      unitCode: _asString(json['unit_code']),
      title: _asString(json['title']),
      description: _asString(json['description']),
      status: _asString(json['status']),
      statusLabel: _asString(json['status_label']),
      teamName: _asString(json['team_name']),
      sector: _asString(json['sector']),
      trench: _asString(json['trench']),
      layer: _asString(json['layer']),
      contextCode: _asString(json['context_code']),
      qrValue: _asString(json['qr_value']),
      geometry: UnitGeometry.fromJson(json),
      fragmentCount: _asInt(json['fragment_count']),
      assignedMemberCount: _asInt(json['assigned_member_count']),
      assignedTeam: _asList(json['assigned_team'])
          .map((item) => UnitAssignedTeamMember.fromJson(_asMap(item)))
          .toList(growable: false),
      recentFragments: _asList(json['recent_fragments'])
          .map((item) => FragmentActivitySummary.fromJson(_asMap(item)))
          .toList(growable: false),
    );
  }
}

class UnitDetailData {
  const UnitDetailData({
    required this.site,
    required this.permissions,
    required this.unit,
    required this.availableMembers,
  });

  final SupervisorSite site;
  final SitePermissions permissions;
  final UnitDetailRecord unit;
  final List<UnitAvailableMember> availableMembers;

  factory UnitDetailData.fromJson(Map<String, dynamic> json) {
    return UnitDetailData(
      site: SupervisorSite.fromJson(_asMap(json['site'])),
      permissions: SitePermissions.fromJson(_asMap(json['permissions'])),
      unit: UnitDetailRecord.fromJson(_asMap(json['unit'])),
      availableMembers: _asList(json['available_members'])
          .map((item) => UnitAvailableMember.fromJson(_asMap(item)))
          .toList(growable: false),
    );
  }
}

class SitePermissions {
  const SitePermissions({
    required this.canSwitchSite,
    required this.canManageTeam,
    required this.canManageUnits,
    required this.canInviteMembers,
    required this.canUploadPermit,
    required this.canRequestPermitRenewal,
  });

  final bool canSwitchSite;
  final bool canManageTeam;
  final bool canManageUnits;
  final bool canInviteMembers;
  final bool canUploadPermit;
  final bool canRequestPermitRenewal;

  factory SitePermissions.fromJson(Map<String, dynamic> json) {
    return SitePermissions(
      canSwitchSite: _asBool(json['can_switch_site']),
      canManageTeam: _asBool(json['can_manage_team']),
      canManageUnits: _asBool(json['can_manage_units']),
      canInviteMembers: _asBool(json['can_invite_members']),
      canUploadPermit: _asBool(json['can_upload_permit']),
      canRequestPermitRenewal: _asBool(json['can_request_permit_renewal']),
    );
  }
}

class SiteSettingsData {
  const SiteSettingsData({
    required this.activeMembership,
    required this.site,
    required this.permit,
    required this.permissions,
  });

  final SupervisorMembership activeMembership;
  final SupervisorSite site;
  final SupervisorPermitSummary permit;
  final SitePermissions permissions;

  factory SiteSettingsData.fromJson(Map<String, dynamic> json) {
    return SiteSettingsData(
      activeMembership: SupervisorMembership.fromJson(
        _asMap(json['active_membership']),
      ),
      site: SupervisorSite.fromJson(_asMap(json['site'])),
      permit: SupervisorPermitSummary.fromJson(_asMap(json['permit'])),
      permissions: SitePermissions.fromJson(_asMap(json['permissions'])),
    );
  }
}

class PermitRenewalMutationResult {
  const PermitRenewalMutationResult({
    required this.renewalRequest,
    required this.settings,
  });

  final PermitRenewalRequestInfo renewalRequest;
  final SiteSettingsData settings;

  factory PermitRenewalMutationResult.fromJson(Map<String, dynamic> json) {
    return PermitRenewalMutationResult(
      renewalRequest: PermitRenewalRequestInfo.fromJson(
        _asMap(json['renewal_request']),
      ),
      settings: SiteSettingsData.fromJson(_asMap(json['settings'])),
    );
  }
}

List<dynamic> _asList(dynamic value) {
  if (value is List) {
    return value;
  }
  return const <dynamic>[];
}

Map<String, dynamic> _asMap(dynamic value) {
  if (value is Map<String, dynamic>) {
    return value;
  }
  if (value is Map) {
    return Map<String, dynamic>.from(value);
  }
  return const <String, dynamic>{};
}

String _asString(dynamic value) {
  return value == null ? '' : value.toString();
}

String? _nullableString(dynamic value) {
  final resolved = _asString(value).trim();
  return resolved.isEmpty ? null : resolved;
}

bool _asBool(dynamic value) {
  if (value is bool) {
    return value;
  }
  if (value is num) {
    return value != 0;
  }
  if (value is String) {
    return value.toLowerCase() == 'true';
  }
  return false;
}

int _asInt(dynamic value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value) ?? 0;
  }
  return 0;
}

int? _nullableInt(dynamic value) {
  if (value == null || value.toString().trim().isEmpty) {
    return null;
  }
  return _asInt(value);
}

DateTime? _asDateTime(dynamic value) {
  final raw = _nullableString(value);
  if (raw == null) {
    return null;
  }
  return DateTime.tryParse(raw);
}
