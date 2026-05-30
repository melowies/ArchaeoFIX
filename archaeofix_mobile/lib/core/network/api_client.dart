import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../features/auth/data/models/auth_tokens.dart';
import '../constants/api_endpoints.dart';
import '../config/env.dart';
import '../storage/token_storage.dart';

typedef SessionExpiredCallback = FutureOr<void> Function();

class ApiClient {
  ApiClient({
    required TokenStorage tokenStorage,
    SessionExpiredCallback? onSessionExpired,
  }) : _tokenStorage = tokenStorage,
       _onSessionExpired = onSessionExpired,
       dio = Dio(
         BaseOptions(
           baseUrl: Env.apiBaseUrl,
           connectTimeout: const Duration(seconds: 20),
           receiveTimeout: const Duration(seconds: 20),
           headers: const {'Accept': 'application/json'},
         ),
       ),
       _refreshDio = Dio(
         BaseOptions(
           baseUrl: Env.apiBaseUrl,
           connectTimeout: const Duration(seconds: 20),
           receiveTimeout: const Duration(seconds: 20),
           headers: const {'Accept': 'application/json'},
         ),
       ) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (_publicAuthPaths.contains(options.path)) {
            handler.next(options);
            return;
          }

          final accessToken = await _tokenStorage.readAccessToken();

          if (accessToken != null && accessToken.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $accessToken';
          }

          handler.next(options);
        },
        onError: (error, handler) async {
          final request = error.requestOptions;
          final shouldRetry = _shouldAttemptTokenRefresh(error);

          if (!shouldRetry) {
            handler.next(error);
            return;
          }

          final refreshedTokens = await _refreshTokens();
          if (refreshedTokens == null) {
            handler.next(error);
            return;
          }

          final retryHeaders = Map<String, dynamic>.from(request.headers)
            ..['Authorization'] = 'Bearer ${refreshedTokens.accessToken}';
          final retryExtra = Map<String, dynamic>.from(request.extra)
            ..['auth_retry'] = true;

          try {
            final response = await dio.fetch<dynamic>(
              request.copyWith(headers: retryHeaders, extra: retryExtra),
            );
            handler.resolve(response);
          } on DioException catch (retryError) {
            handler.next(retryError);
          }
        },
      ),
    );

    if (kDebugMode) {
      dio.interceptors.add(
        LogInterceptor(requestBody: true, responseBody: false),
      );
    }
  }

  final TokenStorage _tokenStorage;
  final SessionExpiredCallback? _onSessionExpired;
  final Dio dio;
  final Dio _refreshDio;
  Future<AuthTokens?>? _refreshFuture;

  static const _publicAuthPaths = <String>{
    ApiEndpoints.signup,
    ApiEndpoints.login,
    ApiEndpoints.forgotPassword,
    ApiEndpoints.resetPassword,
    ApiEndpoints.setupExcavationAccess,
  };

  Future<AuthTokens?> _refreshTokens() {
    final inFlightRefresh = _refreshFuture;
    if (inFlightRefresh != null) {
      return inFlightRefresh;
    }

    final completer = Completer<AuthTokens?>();
    _refreshFuture = completer.future;

    () async {
      try {
        final refreshToken = await _tokenStorage.readRefreshToken();
        if (refreshToken == null || refreshToken.isEmpty) {
          await _clearSession();
          completer.complete(null);
          return;
        }

        final response = await _refreshDio.post(
          ApiEndpoints.refresh,
          data: {'refresh': refreshToken},
        );
        final tokens = AuthTokens.fromJson(
          Map<String, dynamic>.from(response.data as Map),
        );
        await _tokenStorage.saveTokens(tokens);
        completer.complete(tokens);
      } on DioException catch (error) {
        if (_isInvalidRefreshError(error)) {
          await _clearSession();
        }
        completer.complete(null);
      } catch (_) {
        completer.complete(null);
      } finally {
        _refreshFuture = null;
      }
    }();

    return completer.future;
  }

  bool _shouldAttemptTokenRefresh(DioException error) {
    final request = error.requestOptions;
    return error.response?.statusCode == 401 &&
        request.path != ApiEndpoints.refresh &&
        !_publicAuthPaths.contains(request.path) &&
        request.extra['auth_retry'] != true;
  }

  bool _isInvalidRefreshError(DioException error) {
    final statusCode = error.response?.statusCode;
    return statusCode == 400 || statusCode == 401;
  }

  Future<void> _clearSession() async {
    await _tokenStorage.clear();
    await Future.sync(() => _onSessionExpired?.call());
  }
}
