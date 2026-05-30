abstract final class ApiEndpoints {
  static const signup = '/auth/signup/';
  static const login = '/auth/login/';
  static const refresh = '/auth/refresh/';
  static const me = '/auth/me/';
  static const forgotPassword = '/auth/forgot-password/';
  static const resetPassword = '/auth/reset-password/';
  static const changePassword = '/auth/change-password/';
  static const setupExcavationAccess = '/fieldwork/site-access-requests/';
  static const fieldHome = '/field/home/';
  static const expertDashboard = '/expert/dashboard/';
  static const expertQueue = '/expert/queue/';
  static const expertActivity = '/expert/activity/';
  static const supervisorDashboard = '/supervisor/dashboard/';
  static const siteMemberships = '/sites/memberships/';
  static const siteSwitch = '/sites/switch/';
  static const currentSiteAssignedUnits = '/sites/current/units/assigned/';
  static const currentSiteLocationOptions = '/sites/current/location/options/';
  static const currentSiteQrResolve = '/sites/current/qr/resolve/';
  static const currentSiteMyFragments = '/sites/current/fragments/mine/';
  static const currentSiteTeam = '/sites/current/team/';
  static const currentSiteInvitations = '/sites/current/invitations/';
  static const currentSiteUnits = '/sites/current/units/';
  static const currentSiteSettings = '/sites/current/settings/';
  static const currentSitePermitUpload = '/sites/current/permit/upload/';
  static const currentSitePermitRenewRequest =
      '/sites/current/permit/renew-request/';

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

  static String currentSiteFragmentDetail(int fragmentId) {
    return '/sites/current/fragments/$fragmentId/';
  }

  static String currentSiteFragmentLocation(int fragmentId) {
    return '${currentSiteFragmentDetail(fragmentId)}location/';
  }

  static String currentSiteFragmentBasicInfo(int fragmentId) {
    return '${currentSiteFragmentDetail(fragmentId)}basic-info/';
  }

  static String currentSiteFragmentFieldNote(int fragmentId) {
    return '${currentSiteFragmentDetail(fragmentId)}field-note/';
  }

  static String currentSiteFragmentPhotos(int fragmentId) {
    return '${currentSiteFragmentDetail(fragmentId)}photos/';
  }

  static String currentSiteFragmentPhotoDetail(int fragmentId, int photoId) {
    return '${currentSiteFragmentPhotos(fragmentId)}$photoId/';
  }

  static String currentSiteFragmentPhotoReorder(int fragmentId) {
    return '${currentSiteFragmentPhotos(fragmentId)}reorder/';
  }

  static String currentSiteFragmentSubmitForReview(int fragmentId) {
    return '${currentSiteFragmentDetail(fragmentId)}submit-for-review/';
  }

  static String currentSiteFragmentSaveDraft(int fragmentId) {
    return '${currentSiteFragmentDetail(fragmentId)}save-draft/';
  }

  static String currentSiteFragmentEditMenuSummary(int fragmentId) {
    return '${currentSiteFragmentDetail(fragmentId)}edit-menu-summary/';
  }

  static String expertCaseReview(int fragmentId) {
    return '/expert/fragments/$fragmentId/case-review/';
  }

  static String expertBrokenEdges(int fragmentId) {
    return '/expert/fragments/$fragmentId/broken-edges/';
  }

  static String expertBrokenEdgeReview(int fragmentId, int candidateId) {
    return '${expertBrokenEdges(fragmentId)}$candidateId/';
  }

  static String expertMatchExplorer(int fragmentId) {
    return '/expert/fragments/$fragmentId/match-explorer/';
  }

  static String expertComparison(int fragmentId) {
    return '/expert/fragments/$fragmentId/comparison/';
  }

  static String expertDecision(int fragmentId) {
    return '/expert/fragments/$fragmentId/decision/';
  }
}
