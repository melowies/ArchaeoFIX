import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/signup_screen.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/fragments/presentation/screens/fragment_add_screen.dart';
import '../../features/fragments/presentation/screens/fragment_list_screen.dart';
import '../../features/home/presentation/screens/home_screen.dart';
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

      if (status == AuthStatus.initializing) {
        return location == AppRoutes.splash ? null : AppRoutes.splash;
      }

      if (!isAuthenticated) {
        return (location == AppRoutes.login || location == AppRoutes.signup)
            ? null
            : AppRoutes.login;
      }

      if (
          location == AppRoutes.splash ||
          location == AppRoutes.login ||
          location == AppRoutes.signup) {
        return AppRoutes.home;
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
