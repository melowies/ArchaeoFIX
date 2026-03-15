import 'package:flutter_dotenv/flutter_dotenv.dart';

class Env {
  static const _fallbackBaseUrl = 'https://api.example.com/api/v1';

  static String get apiBaseUrl {
    final configuredValue = dotenv.env['API_BASE_URL'];

    if (configuredValue == null || configuredValue.trim().isEmpty) {
      return _fallbackBaseUrl;
    }

    return configuredValue;
  }

  static bool get isUsingFallback => apiBaseUrl == _fallbackBaseUrl;
}
