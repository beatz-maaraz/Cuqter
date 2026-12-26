/// Runtime configuration loaded from protected build-time environment
/// variables (`--dart-define-from-file=.env`).
///
/// No backend URLs or server addresses are hardcoded in source code.
class AppConfig {
  AppConfig._();

  static const String _rawFcmBackendUrl = String.fromEnvironment(
    'FCM_BACKEND_URL',
    defaultValue: '',
  );

  /// Normalized base URL for the push notification backend, or empty string
  /// if not supplied via environment configuration.
  static String get fcmBackendUrl {
    final trimmed = _rawFcmBackendUrl.trim();
    if (trimmed.isEmpty) return '';
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  static bool get isFcmBackendConfigured => fcmBackendUrl.isNotEmpty;
}
