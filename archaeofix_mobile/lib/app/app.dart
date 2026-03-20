import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/network/api_client.dart';
import '../core/storage/token_storage.dart';
import '../features/auth/data/repositories/auth_repository.dart';
import '../features/auth/data/services/auth_service.dart';
import '../features/auth/providers/auth_provider.dart';
import '../features/fragments/data/repositories/fragment_repository.dart';
import '../features/fragments/data/services/fragment_service.dart';
import '../features/fragments/providers/fragment_provider.dart';
import '../features/home/data/repositories/supervisor_repository.dart';
import '../features/home/data/services/supervisor_service.dart';
import '../features/home/providers/supervisor_refresh_notifier.dart';
import '../features/upload/data/upload_repository.dart';
import '../features/upload/data/upload_service.dart';
import '../features/upload/providers/upload_provider.dart';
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
  late final FragmentProvider _fragmentProvider;
  late final UploadProvider _uploadProvider;
  late final SupervisorRepository _supervisorRepository;
  late final SupervisorRefreshNotifier _supervisorRefreshNotifier;
  late final AppRouter _appRouter;

  @override
  void initState() {
    super.initState();

    _tokenStorage = TokenStorage();
    _apiClient = ApiClient(tokenStorage: _tokenStorage);

    final authRepository = AuthRepository(
      authService: AuthService(_apiClient.dio),
      tokenStorage: _tokenStorage,
    );
    final fragmentRepository = FragmentRepository(
      fragmentService: FragmentService(_apiClient.dio),
    );
    _supervisorRepository = SupervisorRepository(
      supervisorService: SupervisorService(_apiClient.dio),
    );
    final uploadRepository = UploadRepository(
      uploadService: UploadService(_apiClient.dio),
    );

    _authProvider = AuthProvider(authRepository: authRepository);
    _fragmentProvider = FragmentProvider(
      fragmentRepository: fragmentRepository,
    );
    _uploadProvider = UploadProvider(uploadRepository: uploadRepository);
    _supervisorRefreshNotifier = SupervisorRefreshNotifier();
    _appRouter = AppRouter(_authProvider);

    unawaited(_authProvider.bootstrap());
  }

  @override
  void dispose() {
    _authProvider.dispose();
    _fragmentProvider.dispose();
    _uploadProvider.dispose();
    _supervisorRefreshNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<TokenStorage>.value(value: _tokenStorage),
        Provider<ApiClient>.value(value: _apiClient),
        Provider<SupervisorRepository>.value(value: _supervisorRepository),
        ChangeNotifierProvider<SupervisorRefreshNotifier>.value(
          value: _supervisorRefreshNotifier,
        ),
        ChangeNotifierProvider<AuthProvider>.value(value: _authProvider),
        ChangeNotifierProvider<FragmentProvider>.value(
          value: _fragmentProvider,
        ),
        ChangeNotifierProvider<UploadProvider>.value(value: _uploadProvider),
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
