import 'package:flutter_dotenv/flutter_dotenv.dart';

class Env {
  static const _fallbackBaseUrl = 'https://api.example.com/api/v1';
  static const _dartDefineBaseUrl = String.fromEnvironment('API_BASE_URL');

  static String get apiBaseUrl {
    final configuredValue = _dartDefineBaseUrl.trim().isNotEmpty
        ? _dartDefineBaseUrl
        : dotenv.env['API_BASE_URL'];

    if (configuredValue == null || configuredValue.trim().isEmpty) {
      return _fallbackBaseUrl;
    }

    return configuredValue.trim();
  }

  static bool get isUsingFallback => apiBaseUrl == _fallbackBaseUrl;
}
