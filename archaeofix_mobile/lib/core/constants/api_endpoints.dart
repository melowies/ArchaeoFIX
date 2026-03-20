abstract final class ApiEndpoints {
  static const signup = '/auth/signup/';
  static const login = '/auth/login/';
  static const refresh = '/auth/refresh/';
  static const me = '/auth/me/';
  static const changePassword = '/auth/change-password/';
  static const supervisorDashboard = '/supervisor/dashboard/';
  static const siteMemberships = '/sites/memberships/';
  static const siteSwitch = '/sites/switch/';
  static const currentSiteTeam = '/sites/current/team/';
  static const currentSiteInvitations = '/sites/current/invitations/';
  static const currentSiteUnits = '/sites/current/units/';
  static const currentSiteSettings = '/sites/current/settings/';
  static const currentSitePermitUpload = '/sites/current/permit/upload/';
  static const currentSitePermitRenewRequest =
      '/sites/current/permit/renew-request/';
  static const fragments = '/ceramics/fragments/';
  static const fragmentImages = '/ceramics/fragment-images/';

  static String currentSiteTeamDetail(int membershipId) {
    return '$currentSiteTeam$membershipId/';
  }

  static String currentSiteUnitDetail(int unitId) {
    return '$currentSiteUnits$unitId/';
  }

  static String currentSiteUnitAssignMembers(int unitId) {
    return '${currentSiteUnitDetail(unitId)}assign-members/';
  }

  static String currentSiteUnitUnassignMember(int unitId) {
    return '${currentSiteUnitDetail(unitId)}unassign-member/';
  }

  static String fragmentImageUpload(String fragmentId) {
    return fragmentImages;
  }
}
