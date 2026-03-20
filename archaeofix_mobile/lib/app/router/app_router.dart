import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/screens/forgot_password_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/setup_excavation_access_screen.dart';
import '../../features/auth/presentation/screens/signup_screen.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/fragments/presentation/screens/fragment_add_screen.dart';
import '../../features/fragments/presentation/screens/fragment_list_screen.dart';
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/home/presentation/screens/access_details_screen.dart';
import '../../features/home/presentation/screens/change_password_screen.dart';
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
import '../../features/qr/presentation/screens/qr_scan_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import '../../features/upload/presentation/screens/image_upload_screen.dart';
import 'app_routes.dart';

class AppRouter {
  AppRouter(this._authProvider);

  final AuthProvider _authProvider;

  late final GoRouter router = GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: _authProvider,
    redirect: (context, state) {
      final location = state.matchedLocation;
      final status = _authProvider.status;
      final isAuthenticated = _authProvider.isAuthenticated;
      final shouldUseSupervisorDashboard =
          _authProvider.currentUser?.isSupervisor ?? false;
      final authenticatedHome = shouldUseSupervisorDashboard
          ? AppRoutes.supervisorDashboard
          : AppRoutes.home;

      if (status == AuthStatus.initializing) {
        return location == AppRoutes.splash ? null : AppRoutes.splash;
      }

      if (!isAuthenticated) {
        return (location == AppRoutes.login ||
                location == AppRoutes.signup ||
                location == AppRoutes.forgotPassword ||
                location == AppRoutes.setupExcavationAccess)
            ? null
            : AppRoutes.login;
      }

      if (location == AppRoutes.supervisorDashboard &&
          !shouldUseSupervisorDashboard) {
        return AppRoutes.home;
      }

      if (location == AppRoutes.home && shouldUseSupervisorDashboard) {
        return AppRoutes.supervisorDashboard;
      }

      if (location == AppRoutes.splash ||
          location == AppRoutes.login ||
          location == AppRoutes.signup ||
          location == AppRoutes.forgotPassword ||
          location == AppRoutes.setupExcavationAccess) {
        return authenticatedHome;
      }

      return null;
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
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.fragments,
        builder: (context, state) => const FragmentListScreen(),
      ),
      GoRoute(
        path: AppRoutes.fragmentAdd,
        builder: (context, state) => const FragmentAddScreen(),
      ),
      GoRoute(
        path: AppRoutes.upload,
        builder: (context, state) => const ImageUploadScreen(),
      ),
      GoRoute(
        path: AppRoutes.qr,
        builder: (context, state) => const QrScanScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) => const SettingsScreen(),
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
