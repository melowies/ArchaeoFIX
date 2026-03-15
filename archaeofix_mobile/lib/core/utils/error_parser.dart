import 'package:dio/dio.dart';

class ApiErrorParser {
  static String fromException(
    Object error, {
    String fallbackMessage = 'Something went wrong.',
  }) {
    if (error is DioException) {
      final data = error.response?.data;

      if (data is Map<String, dynamic>) {
        if (data['detail'] is String) {
          return data['detail'] as String;
        }

        for (final entry in data.entries) {
          final value = entry.value;

          if (value is List && value.isNotEmpty) {
            return value.first.toString();
          }

          if (value is String && value.isNotEmpty) {
            return value;
          }
        }
      }

      if (data is String && data.isNotEmpty) {
        return data;
      }

      return error.message ?? fallbackMessage;
    }

    return fallbackMessage;
  }
}
