import 'package:archaeofix_mobile/app/router/app_router.dart';
import 'package:archaeofix_mobile/app/router/app_routes.dart';
import 'package:archaeofix_mobile/features/auth/data/models/user_model.dart';
import 'package:archaeofix_mobile/features/auth/providers/auth_provider.dart';
import 'package:flutter_test/flutter_test.dart';

User _buildUser({required String role, required bool isSupervisor}) {
  final membership = UserSiteMembership(
    id: 'membership-$role',
    role: role,
    siteId: 'site-1',
    siteCode: 'SITE-1',
    siteName: 'Active Site',
    siteStatus: 'ACTIVE',
    isSupervisor: isSupervisor,
  );
  return User(
    id: 'user-$role',
    email: '$role@example.com',
    fullName: '$role user',
    isSuperuser: false,
    isActive: true,
    activeRole: role,
    isSupervisor: isSupervisor,
    activeSiteId: membership.siteId,
    activeSiteCode: membership.siteCode,
    activeSiteName: membership.siteName,
    activeSiteStatus: membership.siteStatus,
    activeMembership: membership,
    siteMemberships: [membership],
    membershipsListProvided: true,
    membershipsSourceKey: 'memberships',
  );
}

void main() {
  group('resolveAppRedirect', () {
    test('keeps supervisors on supervisor routes', () {
      final user = _buildUser(role: 'Supervisor', isSupervisor: true);

      final redirect = resolveAppRedirect(
        location: AppRoutes.team,
        status: AuthStatus.authenticated,
        isAuthenticated: true,
        currentUser: user,
      );

      expect(redirect, isNull);
    });

    test('redirects field staff away from supervisor-only routes', () {
      final user = _buildUser(role: 'Field Staff', isSupervisor: false);

      final redirect = resolveAppRedirect(
        location: AppRoutes.team,
        status: AuthStatus.authenticated,
        isAuthenticated: true,
        currentUser: user,
      );

      expect(redirect, AppRoutes.home);
    });

    test('redirects experts away from supervisor-only routes', () {
      final user = _buildUser(
        role: 'Expert Archaeologist',
        isSupervisor: false,
      );

      final redirect = resolveAppRedirect(
        location: AppRoutes.supervisorAccount,
        status: AuthStatus.authenticated,
        isAuthenticated: true,
        currentUser: user,
      );

      expect(redirect, AppRoutes.expertDashboard);
    });

    test('keeps switch site available to field staff', () {
      final user = _buildUser(role: 'Field Staff', isSupervisor: false);

      final redirect = resolveAppRedirect(
        location: AppRoutes.switchSite,
        status: AuthStatus.authenticated,
        isAuthenticated: true,
        currentUser: user,
      );

      expect(redirect, isNull);
    });

    test('keeps setup access available before sign in', () {
      final redirect = resolveAppRedirect(
        location: AppRoutes.setupExcavationAccess,
        status: AuthStatus.unauthenticated,
        isAuthenticated: false,
      );

      expect(redirect, isNull);
    });

    test(
      'keeps setup access available for accounts without active membership',
      () {
        const user = User(
          id: 'user-no-access',
          email: 'no-access@example.com',
          fullName: 'No Access User',
          isSuperuser: false,
          isActive: true,
          membershipsListProvided: true,
          membershipsSourceKey: 'memberships',
        );

        final redirect = resolveAppRedirect(
          location: AppRoutes.setupExcavationAccess,
          status: AuthStatus.authenticated,
          isAuthenticated: true,
          currentUser: user,
        );

        expect(redirect, isNull);
      },
    );
  });
}
