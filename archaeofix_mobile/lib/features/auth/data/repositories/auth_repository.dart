import 'package:dio/dio.dart';

import '../../../../core/storage/token_storage.dart';
import '../models/auth_tokens.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';

class AuthRepository {
  AuthRepository({
    required AuthService authService,
    required TokenStorage tokenStorage,
  }) : _authService = authService,
       _tokenStorage = tokenStorage;

  final AuthService _authService;
  final TokenStorage _tokenStorage;

  Future<User> signUp({
    required String fullName,
    required String email,
    required String password,
  }) {
    return _authService.signUp(
      fullName: fullName,
      email: email,
      password: password,
    );
  }

  Future<User> login({required String email, required String password}) async {
    try {
      final tokens = await _authService.login(email: email, password: password);
      await _tokenStorage.saveTokens(tokens);
      return _authService.getCurrentUser();
    } catch (_) {
      await _tokenStorage.clear();
      rethrow;
    }
  }

  Future<User?> restoreSession() async {
    final tokens = await _tokenStorage.readTokens();
    if (tokens == null) {
      return null;
    }

    try {
      return await _authService.getCurrentUser();
    } on DioException catch (error) {
      if (error.response?.statusCode == 401) {
        final refreshedTokens = await refreshSession();
        if (refreshedTokens != null) {
          return _authService.getCurrentUser();
        }
      }

      await _tokenStorage.clear();
      return null;
    } catch (_) {
      await _tokenStorage.clear();
      return null;
    }
  }

  Future<AuthTokens?> refreshSession() async {
    final refreshToken = await _tokenStorage.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) {
      return null;
    }

    final tokens = await _authService.refresh(refreshToken);
    await _tokenStorage.saveTokens(tokens);
    return tokens;
  }

  Future<User> refreshCurrentUser() {
    return _authService.getCurrentUser();
  }

  Future<User> updateProfile({required String fullName}) {
    return _authService.updateProfile(fullName: fullName);
  }

  Future<void> requestPasswordReset({required String email}) {
    return _authService.requestPasswordReset(email: email);
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) {
    return _authService.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
      confirmPassword: confirmPassword,
    );
  }

  Future<void> logout() async {
    await _tokenStorage.clear();
  }
}
