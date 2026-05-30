import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/screens/forgot_password_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/no_excavation_access_screen.dart';
import '../../features/auth/presentation/screens/setup_excavation_access_screen.dart';
import '../../features/auth/presentation/screens/signup_screen.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/auth/data/models/user_model.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/expert_review/presentation/screens/expert_review_flow.dart';
import '../../features/expert_review/presentation/screens/expert_settings_screen.dart';
import '../../features/fragments/presentation/screens/field_staff_fragment_flow.dart';
import '../../features/home/presentation/screens/access_details_screen.dart';
import '../../features/home/presentation/screens/change_password_screen.dart';
import '../../features/home/presentation/screens/field_staff_home_page.dart';
import '../../features/home/presentation/screens/field_staff_unit_workspace_page.dart';
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/home/presentation/screens/invite_member_screen.dart';
import '../../features/home/presentation/screens/request_permit_renewal_screen.dart';
import '../../features/home/presentation/screens/site_settings_screen.dart';
import '../../features/home/presentation/screens/switch_site_screen.dart';
import '../../features/home/presentation/screens/upload_new_permit_screen.dart';
import '../../features/home/presentation/screens/supervisor_account_screen.dart';
import '../../features/home/presentation/screens/supervisor_dashboard_screen.dart';
import '../../features/home/presentation/screens/team_screen.dart';
import '../../features/home/presentation/screens/units_screen.dart';
import '../../features/home/presentation/screens/view_permit_document_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import 'app_routes.dart';

String? resolveAppRedirect({
  required String location,
  required AuthStatus status,
  required bool isAuthenticated,
  User? currentUser,
}) {
  final hasActiveMembership = currentUser?.hasActiveMembership ?? false;
  final shouldUseSupervisorDashboard = currentUser?.isSupervisor ?? false;
  final shouldUseExpertDashboard = currentUser?.isExpertArchaeologist ?? false;
  final authenticatedHome = !hasActiveMembership
      ? AppRoutes.noExcavationAccess
      : shouldUseSupervisorDashboard
      ? AppRoutes.supervisorDashboard
      : shouldUseExpertDashboard
      ? AppRoutes.expertDashboard
      : AppRoutes.home;
  final isSetupAccessRoute = location == AppRoutes.setupExcavationAccess;
  final isNoAccessRoute = location == AppRoutes.noExcavationAccess;
  final isSupervisorRoute =
      location == AppRoutes.supervisorDashboard ||
      location == AppRoutes.team ||
      location == AppRoutes.units ||
      location == AppRoutes.inviteMember ||
      location == AppRoutes.siteSettings ||
      location == AppRoutes.uploadNewPermit ||
      location == AppRoutes.viewPermitDocument ||
      location == AppRoutes.requestPermitRenewal ||
      location == AppRoutes.supervisorAccount ||
      location == AppRoutes.changePassword ||
      location == AppRoutes.accessDetails;
  final isFieldStaffRoute =
      location == AppRoutes.home ||
      location == AppRoutes.fieldRecords ||
      location == AppRoutes.fieldUnits ||
      location == AppRoutes.fieldUnitWorkspace ||
      location == AppRoutes.fieldAddFragment ||
      location == AppRoutes.fieldQrScan ||
      location == AppRoutes.fieldManualLocation ||
      location == AppRoutes.fieldUploadPhotos ||
      location == AppRoutes.settings ||
      location == AppRoutes.settingsAccount ||
      location == AppRoutes.settingsChangePassword;
  final isExpertRoute =
      location == AppRoutes.expertDashboard ||
      location == AppRoutes.expertQueue ||
      location == AppRoutes.expertActivity ||
      location == AppRoutes.expertSettings ||
      location == AppRoutes.expertSettingsChangePassword ||
      location == AppRoutes.expertFragmentDetail ||
      location == AppRoutes.expertSuggestedMatches ||
      location == AppRoutes.expertComparison ||
      location == AppRoutes.expertDecisionPanel;

  if (status == AuthStatus.initializing) {
    return location == AppRoutes.splash ? null : AppRoutes.splash;
  }

  if (!isAuthenticated) {
    return (location == AppRoutes.login ||
            location == AppRoutes.signup ||
            location == AppRoutes.forgotPassword ||
            isSetupAccessRoute)
        ? null
        : AppRoutes.login;
  }

  if (!hasActiveMembership) {
    return (isNoAccessRoute || isSetupAccessRoute)
        ? null
        : AppRoutes.noExcavationAccess;
  }

  if (!shouldUseSupervisorDashboard && isSupervisorRoute) {
    return authenticatedHome;
  }

  if (location == AppRoutes.home &&
      (shouldUseSupervisorDashboard || shouldUseExpertDashboard)) {
    return authenticatedHome;
  }

  if (shouldUseSupervisorDashboard && (isFieldStaffRoute || isExpertRoute)) {
    return AppRoutes.supervisorDashboard;
  }

  if (shouldUseExpertDashboard && isFieldStaffRoute) {
    return AppRoutes.expertDashboard;
  }

  if (!shouldUseExpertDashboard && isExpertRoute) {
    return authenticatedHome;
  }

  if (isNoAccessRoute) {
    return authenticatedHome;
  }

  if (isSetupAccessRoute) {
    return authenticatedHome;
  }

  if (location == AppRoutes.splash ||
      location == AppRoutes.login ||
      location == AppRoutes.signup ||
      location == AppRoutes.forgotPassword) {
    return authenticatedHome;
  }

  return null;
}

class AppRouter {
  AppRouter(this._authProvider);

  final AuthProvider _authProvider;

  late final GoRouter router = GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: _authProvider,
    redirect: (context, state) {
      return resolveAppRedirect(
        location: state.matchedLocation,
        status: _authProvider.status,
        isAuthenticated: _authProvider.isAuthenticated,
        currentUser: _authProvider.currentUser,
      );
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.signup,
        builder: (context, state) => const SignUpScreen(),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.setupExcavationAccess,
        builder: (context, state) => const SetupExcavationAccessScreen(),
      ),
      GoRoute(
        path: AppRoutes.noExcavationAccess,
        builder: (context, state) => const NoExcavationAccessScreen(),
      ),
      GoRoute(
        path: AppRoutes.supervisorDashboard,
        builder: (context, state) => SupervisorDashboardPage(
          key: ValueKey(
            'supervisor-dashboard-${_authProvider.currentUser?.activeSiteId ?? 'none'}',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.team,
        builder: (context, state) => TeamPage(
          key: ValueKey(
            'team-${_authProvider.currentUser?.activeSiteId ?? 'none'}',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.units,
        builder: (context, state) => UnitsPage(
          key: ValueKey(
            'units-${_authProvider.currentUser?.activeSiteId ?? 'none'}',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.inviteMember,
        builder: (context, state) => const InviteMemberPage(),
      ),
      GoRoute(
        path: AppRoutes.siteSettings,
        builder: (context, state) => const SiteSettingsPage(),
      ),
      GoRoute(
        path: AppRoutes.uploadNewPermit,
        builder: (context, state) => const UploadNewPermitPage(),
      ),
      GoRoute(
        path: AppRoutes.viewPermitDocument,
        builder: (context, state) => const ViewPermitDocumentPage(),
      ),
      GoRoute(
        path: AppRoutes.requestPermitRenewal,
        builder: (context, state) => const RequestPermitRenewalPage(),
      ),
      GoRoute(
        path: AppRoutes.switchSite,
        builder: (context, state) => const SwitchSitePage(),
      ),
      GoRoute(
        path: AppRoutes.supervisorAccount,
        builder: (context, state) => const SupervisorAccountPage(),
      ),
      GoRoute(
        path: AppRoutes.changePassword,
        builder: (context, state) => const ChangePasswordPage(),
      ),
      GoRoute(
        path: AppRoutes.accessDetails,
        builder: (context, state) => const AccessDetailsPage(),
      ),
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) => HomeScreen(
          key: ValueKey(
            'field-home-${_authProvider.currentUser?.activeMembership?.id ?? 'none'}',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.expertDashboard,
        builder: (context, state) => ExpertReviewDashboardPage(
          key: ValueKey(
            'expert-dashboard-${_authProvider.currentUser?.activeMembership?.id ?? 'none'}',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.expertQueue,
        builder: (context, state) => ExpertReviewQueuePage(
          key: ValueKey(
            'expert-queue-${_authProvider.currentUser?.activeMembership?.id ?? 'none'}',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.expertActivity,
        builder: (context, state) => ExpertReviewActivityPage(
          key: ValueKey(
            'expert-activity-${_authProvider.currentUser?.activeMembership?.id ?? 'none'}',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.expertSettings,
        builder: (context, state) => const ExpertSettingsPage(),
      ),
      GoRoute(
        path: AppRoutes.expertSettingsChangePassword,
        builder: (context, state) => const ExpertChangePasswordPage(),
      ),
      GoRoute(
        path: AppRoutes.expertFragmentDetail,
        builder: (context, state) => ExpertFragmentDetailPage(
          fragmentId: state.uri.queryParameters['fragment'] ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.expertSuggestedMatches,
        builder: (context, state) => ExpertSuggestedMatchesPage(
          fragmentId: state.uri.queryParameters['fragment'] ?? '',
          initialMode: state.uri.queryParameters['mode'],
        ),
      ),
      GoRoute(
        path: AppRoutes.expertComparison,
        builder: (context, state) => ExpertComparisonPage(
          fragmentId: state.uri.queryParameters['fragment'] ?? '',
          matchId: state.uri.queryParameters['match'],
          candidateId: state.uri.queryParameters['candidate'],
          candidateSource: state.uri.queryParameters['source'],
        ),
      ),
      GoRoute(
        path: AppRoutes.expertDecisionPanel,
        builder: (context, state) => ExpertDecisionPanelPage(
          fragmentId: state.uri.queryParameters['fragment'] ?? '',
          matchId: state.uri.queryParameters['match'],
          candidateId: state.uri.queryParameters['candidate'],
          candidateSource: state.uri.queryParameters['source'],
          initialMode: state.uri.queryParameters['mode'],
        ),
      ),
      GoRoute(
        path: AppRoutes.fieldRecords,
        builder: (context, state) {
          final unitCode = state.uri.queryParameters['unit'];
          return FieldStaffRecordsPage(
            key: ValueKey(
              'field-records-${_authProvider.currentUser?.activeMembership?.id ?? 'none'}-${unitCode ?? 'all'}',
            ),
            initialUnitCode: unitCode,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.fieldUnits,
        builder: (context, state) => FieldStaffUnitsPage(
          key: ValueKey(
            'field-units-${_authProvider.currentUser?.activeMembership?.id ?? 'none'}',
          ),
        ),
      ),
      GoRoute(
        path: AppRoutes.fieldUnitWorkspace,
        builder: (context, state) {
          final unitCode = state.uri.queryParameters['unit'] ?? '';
          return FieldStaffUnitWorkspacePage(
            key: ValueKey(
              'field-unit-workspace-${_authProvider.currentUser?.activeMembership?.id ?? 'none'}-$unitCode',
            ),
            unitCode: unitCode,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.fieldQrScan,
        builder: (context, state) => NewFragmentFlowPage(
          key: ValueKey(
            'field-qr-${state.uri.queryParameters['unit'] ?? 'none'}',
          ),
          initialCaptureSource: 'QR',
          initialUnitCode: state.uri.queryParameters['unit'],
        ),
      ),
      GoRoute(
        path: AppRoutes.fieldManualLocation,
        builder: (context, state) => NewFragmentFlowPage(
          key: ValueKey(
            'field-manual-${state.uri.queryParameters['unit'] ?? 'none'}',
          ),
          initialUnitCode: state.uri.queryParameters['unit'],
        ),
      ),
      GoRoute(
        path: AppRoutes.fieldAddFragment,
        builder: (context, state) => NewFragmentFlowPage(
          key: ValueKey(
            'field-add-${state.uri.queryParameters['unit'] ?? 'none'}',
          ),
          initialUnitCode: state.uri.queryParameters['unit'],
        ),
      ),
      GoRoute(
        path: AppRoutes.fieldUploadPhotos,
        builder: (context, state) =>
            NewFragmentFlowPage(initialStep: NewFragmentFlowStep.photos),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.settingsAccount,
        builder: (context, state) => const AccountSettingsPage(),
      ),
      GoRoute(
        path: AppRoutes.settingsChangePassword,
        builder: (context, state) => const FieldStaffChangePasswordPage(),
      ),
    ],
    errorBuilder: (context, state) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.warning_amber_rounded, size: 48),
                const SizedBox(height: 12),
                Text(
                  'Page not found',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  state.error?.toString() ??
                      'The requested route does not exist.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
