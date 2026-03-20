import 'package:flutter/foundation.dart';

import '../../../core/utils/error_parser.dart';
import '../data/models/user_model.dart';
import '../data/repositories/auth_repository.dart';

enum AuthStatus { initializing, unauthenticated, loading, authenticated }

class AuthProvider extends ChangeNotifier {
  AuthProvider({required AuthRepository authRepository})
    : _authRepository = authRepository;

  final AuthRepository _authRepository;

  AuthStatus _status = AuthStatus.initializing;
  User? _currentUser;
  String? _errorMessage;

  AuthStatus get status => _status;
  User? get currentUser => _currentUser;
  String? get errorMessage => _errorMessage;
  bool get isAuthenticated => _status == AuthStatus.authenticated;
  bool get isBusy =>
      _status == AuthStatus.initializing || _status == AuthStatus.loading;

  void updateCurrentUser(User user) {
    _currentUser = user;
    _status = AuthStatus.authenticated;
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> bootstrap() async {
    _status = AuthStatus.initializing;
    notifyListeners();

    final user = await _authRepository.restoreSession();

    if (user != null) {
      _currentUser = user;
      _status = AuthStatus.authenticated;
    } else {
      _currentUser = null;
      _status = AuthStatus.unauthenticated;
    }

    notifyListeners();
  }

  Future<bool> login({required String email, required String password}) async {
    _status = AuthStatus.loading;
    _errorMessage = null;
    notifyListeners();

    try {
      _currentUser = await _authRepository.login(
        email: email,
        password: password,
      );
      _status = AuthStatus.authenticated;
      notifyListeners();
      return true;
    } catch (error) {
      _currentUser = null;
      _status = AuthStatus.unauthenticated;
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to sign in. Please try again.',
      );
      notifyListeners();
      return false;
    }
  }

  Future<bool> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    _status = AuthStatus.loading;
    _errorMessage = null;
    notifyListeners();

    try {
      await _authRepository.signUp(
        fullName: fullName,
        email: email,
        password: password,
      );

      _currentUser = await _authRepository.login(
        email: email,
        password: password,
      );
      _status = AuthStatus.authenticated;
      notifyListeners();
      return true;
    } catch (error) {
      _currentUser = null;
      _status = AuthStatus.unauthenticated;
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to create account. Please try again.',
      );
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    await _authRepository.logout();
    _currentUser = null;
    _status = AuthStatus.unauthenticated;
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> refreshCurrentUser() async {
    if (_status != AuthStatus.authenticated) {
      return;
    }

    try {
      _currentUser = await _authRepository.refreshCurrentUser();
      _errorMessage = null;
      notifyListeners();
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to refresh the current session.',
      );
      notifyListeners();
    }
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    _errorMessage = null;
    notifyListeners();

    try {
      await _authRepository.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
        confirmPassword: confirmPassword,
      );
      return true;
    } catch (error) {
      _errorMessage = ApiErrorParser.fromException(
        error,
        fallbackMessage: 'Unable to update your password right now.',
      );
      notifyListeners();
      return false;
    }
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }
}
