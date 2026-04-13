import 'package:dio/dio.dart';

import '../../../../core/constants/api_endpoints.dart';
import '../models/auth_tokens.dart';
import '../models/user_model.dart';

class AuthService {
  AuthService(this._dio);

  final Dio _dio;

  Future<User> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final response = await _dio.post(
      ApiEndpoints.signup,
      data: {'full_name': fullName, 'email': email, 'password': password},
    );

    return User.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<AuthTokens> login({
    required String email,
    required String password,
  }) async {
    final response = await _dio.post(
      ApiEndpoints.login,
      data: {'email': email, 'password': password},
    );

    return AuthTokens.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<AuthTokens> refresh(String refreshToken) async {
    final response = await _dio.post(
      ApiEndpoints.refresh,
      data: {'refresh': refreshToken},
    );

    return AuthTokens.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<User> getCurrentUser() async {
    final response = await _dio.get(ApiEndpoints.me);
    return User.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<User> updateProfile({required String fullName}) async {
    final response = await _dio.patch(
      ApiEndpoints.me,
      data: {'full_name': fullName},
    );
    return User.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<void> requestPasswordReset({required String email}) async {
    await _dio.post(ApiEndpoints.forgotPassword, data: {'email': email});
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    required String confirmPassword,
  }) async {
    await _dio.post(
      ApiEndpoints.changePassword,
      data: {
        'current_password': currentPassword,
        'new_password': newPassword,
        'confirm_password': confirmPassword,
      },
    );
  }
}
