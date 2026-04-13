import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/network/api_client.dart';
import '../core/storage/token_storage.dart';
import '../features/auth/data/repositories/auth_repository.dart';
import '../features/auth/data/services/auth_service.dart';
import '../features/auth/providers/auth_provider.dart';
import '../features/expert_review/data/repositories/expert_review_repository.dart';
import '../features/expert_review/data/services/expert_review_service.dart';
import '../features/expert_review/providers/expert_review_provider.dart';
import '../features/field_staff/data/repositories/field_staff_repository.dart';
import '../features/field_staff/data/services/field_staff_service.dart';
import '../features/field_staff/providers/field_staff_provider.dart';
import '../features/home/data/repositories/supervisor_repository.dart';
import '../features/home/data/services/supervisor_service.dart';
import '../features/home/providers/supervisor_refresh_notifier.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';

class ArchaeoFixApp extends StatefulWidget {
  const ArchaeoFixApp({super.key});

  @override
  State<ArchaeoFixApp> createState() => _ArchaeoFixAppState();
}

class _ArchaeoFixAppState extends State<ArchaeoFixApp> {
  late final TokenStorage _tokenStorage;
  late final ApiClient _apiClient;
  late final AuthProvider _authProvider;
  late final ExpertReviewRepository _expertReviewRepository;
  late final ExpertReviewProvider _expertReviewProvider;
  late final FieldStaffRepository _fieldStaffRepository;
  late final FieldStaffProvider _fieldStaffProvider;
  late final SupervisorRepository _supervisorRepository;
  late final SupervisorRefreshNotifier _supervisorRefreshNotifier;
  late final AppRouter _appRouter;
  AuthStatus? _lastObservedAuthStatus;
  String? _lastObservedUserId;

  @override
  void initState() {
    super.initState();

    _tokenStorage = TokenStorage();
    _apiClient = ApiClient(
      tokenStorage: _tokenStorage,
      onSessionExpired: () {
        _authProvider.handleSessionExpired();
      },
    );

    final authRepository = AuthRepository(
      authService: AuthService(_apiClient.dio),
      tokenStorage: _tokenStorage,
    );
    _expertReviewRepository = ExpertReviewRepository(
      expertReviewService: ExpertReviewService(_apiClient.dio),
    );
    _fieldStaffRepository = FieldStaffRepository(
      fieldStaffService: FieldStaffService(_apiClient.dio),
    );
    _supervisorRepository = SupervisorRepository(
      supervisorService: SupervisorService(_apiClient.dio),
    );

    _authProvider = AuthProvider(authRepository: authRepository);
    _expertReviewProvider = ExpertReviewProvider(
      expertReviewRepository: _expertReviewRepository,
    );
    _fieldStaffProvider = FieldStaffProvider(
      fieldStaffRepository: _fieldStaffRepository,
    );
    _supervisorRefreshNotifier = SupervisorRefreshNotifier();
    _appRouter = AppRouter(_authProvider);
    _lastObservedAuthStatus = _authProvider.status;
    _lastObservedUserId = _authProvider.currentUser?.id;
    _authProvider.addListener(_handleAuthStateChanged);

    unawaited(_authProvider.bootstrap());
  }

  void _handleAuthStateChanged() {
    final nextStatus = _authProvider.status;
    final nextUserId = _authProvider.currentUser?.id;
    final wasAuthenticated =
        _lastObservedAuthStatus == AuthStatus.authenticated;
    final isAuthenticated = nextStatus == AuthStatus.authenticated;
    final completedLogin =
        !wasAuthenticated && isAuthenticated && nextUserId != null;
    final switchedAccount =
        wasAuthenticated &&
        isAuthenticated &&
        nextUserId != _lastObservedUserId;
    final signedOut = wasAuthenticated && !isAuthenticated;

    if (completedLogin || switchedAccount || signedOut) {
      _fieldStaffProvider.resetSiteScopedState(notify: false);
      _expertReviewProvider.resetSiteScopedState(notify: false);
    }

    _lastObservedAuthStatus = nextStatus;
    _lastObservedUserId = nextUserId;
  }

  @override
  void dispose() {
    _authProvider.removeListener(_handleAuthStateChanged);
    _authProvider.dispose();
    _expertReviewProvider.dispose();
    _fieldStaffProvider.dispose();
    _supervisorRefreshNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<TokenStorage>.value(value: _tokenStorage),
        Provider<ApiClient>.value(value: _apiClient),
        Provider<ExpertReviewRepository>.value(value: _expertReviewRepository),
        Provider<FieldStaffRepository>.value(value: _fieldStaffRepository),
        Provider<SupervisorRepository>.value(value: _supervisorRepository),
        ChangeNotifierProvider<SupervisorRefreshNotifier>.value(
          value: _supervisorRefreshNotifier,
        ),
        ChangeNotifierProvider<AuthProvider>.value(value: _authProvider),
        ChangeNotifierProvider<ExpertReviewProvider>.value(
          value: _expertReviewProvider,
        ),
        ChangeNotifierProvider<FieldStaffProvider>.value(
          value: _fieldStaffProvider,
        ),
      ],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        title: 'ArchaeoFIX',
        theme: AppTheme.light(),
        routerConfig: _appRouter.router,
      ),
    );
  }
}
