import '../config/env.dart';

String resolveMediaUrl(String? rawUrl) {
  final value = rawUrl?.trim() ?? '';
  if (value.isEmpty) {
    return '';
  }

  final apiBase = Uri.tryParse(Env.apiBaseUrl);
  if (apiBase == null || !apiBase.hasScheme || apiBase.host.isEmpty) {
    return value;
  }

  final apiOrigin = apiBase.replace(path: '/', query: '', fragment: '');
  final mediaUri = Uri.tryParse(value);
  if (mediaUri == null) {
    return value;
  }

  if (!mediaUri.hasScheme || mediaUri.host.isEmpty) {
    final normalizedPath = value.startsWith('/') ? value : '/$value';
    return apiOrigin.resolve(normalizedPath).toString();
  }

  if (_isLoopbackHost(mediaUri.host)) {
    return mediaUri
        .replace(
          scheme: apiBase.scheme,
          host: apiBase.host,
          port: apiBase.hasPort ? apiBase.port : 0,
        )
        .toString();
  }

  return value;
}

bool _isLoopbackHost(String host) {
  final normalized = host.toLowerCase();
  return normalized == 'localhost' ||
      normalized == '127.0.0.1' ||
      normalized == '0.0.0.0' ||
      normalized == '10.0.2.2';
}
