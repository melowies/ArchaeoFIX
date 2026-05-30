import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class ApiErrorParser {
  static String fromException(
    Object error, {
    String fallbackMessage = 'Something went wrong.',
  }) {
    if (error is DioException) {
      final data = error.response?.data;
      final parsedMessage = _messageFromData(data);

      if (parsedMessage != null) {
        _debugLog(error, parsedMessage);
        return parsedMessage;
      }

      final message = error.message ?? fallbackMessage;
      _debugLog(error, message);
      return message;
    }

    if (kDebugMode) {
      debugPrint('API error: ${error.runtimeType}: $error');
    }
    return fallbackMessage;
  }

  static String? _messageFromData(dynamic data) {
    if (data is Map) {
      if (data['detail'] is String &&
          (data['detail'] as String).trim().isNotEmpty) {
        return data['detail'] as String;
      }

      for (final entry in data.entries) {
        final value = entry.value;
        final nested = _messageFromData(value);
        if (nested != null && nested.trim().isNotEmpty) {
          return nested;
        }
      }
    }

    if (data is List && data.isNotEmpty) {
      return _messageFromData(data.first) ?? data.first.toString();
    }

    if (data is String && data.trim().isNotEmpty) {
      return data;
    }

    return null;
  }

  static void _debugLog(DioException error, String message) {
    if (!kDebugMode) {
      return;
    }

    final request = error.requestOptions;
    final statusCode = error.response?.statusCode;
    final method = request.method;
    final uri = request.uri;
    debugPrint('API error $statusCode $method $uri: $message');
  }
}
