import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../features/auth/data/models/auth_tokens.dart';
import '../constants/api_endpoints.dart';
import '../config/env.dart';
import '../storage/token_storage.dart';

class ApiClient {
  ApiClient({required TokenStorage tokenStorage})
    : _tokenStorage = tokenStorage,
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
          final accessToken = await _tokenStorage.readAccessToken();

          if (accessToken != null && accessToken.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $accessToken';
          }

          handler.next(options);
        },
        onError: (error, handler) async {
          final request = error.requestOptions;
          final shouldRetry =
              error.response?.statusCode == 401 &&
              request.path != ApiEndpoints.refresh &&
              request.extra['auth_retry'] != true;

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
  final Dio dio;
  final Dio _refreshDio;
  Future<AuthTokens?>? _refreshFuture;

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
          await _tokenStorage.clear();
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
      } catch (_) {
        await _tokenStorage.clear();
        completer.complete(null);
      } finally {
        _refreshFuture = null;
      }
    }();

    return completer.future;
  }
}
