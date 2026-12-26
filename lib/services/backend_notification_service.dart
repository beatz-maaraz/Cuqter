import 'dart:async';
import 'dart:convert';

import 'package:cuqter/config/app_config.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Result object returned by [BackendNotificationService] containing only
/// safe, generic user-facing status information (never URLs or server details).
class BackendNotificationResult {
  final bool success;
  final String message;

  const BackendNotificationResult({
    required this.success,
    required this.message,
  });
}

/// Sends requests to the configured push-notification backend without exposing
/// the server address, endpoint paths, or internal error payloads to the UI.
class BackendNotificationService {
  BackendNotificationService._();

  static const String _genericErrorMessage =
      'Unable to connect right now. Please try again later.';

  /// Dispatches a JSON notification payload to the configured backend route.
  static Future<BackendNotificationResult> sendPush({
    required String route,
    required Map<String, dynamic> payload,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final baseUrl = AppConfig.fcmBackendUrl;
    if (baseUrl.isEmpty) {
      if (kDebugMode) {
        debugPrint('[BackendNotificationService] Backend config missing.');
      }
      return const BackendNotificationResult(
        success: false,
        message: 'Notification service is currently unavailable.',
      );
    }

    final normalizedRoute = route.startsWith('/') ? route : '/$route';
    final uri = Uri.tryParse('$baseUrl$normalizedRoute');
    if (uri == null) {
      return const BackendNotificationResult(
        success: false,
        message: _genericErrorMessage,
      );
    }

    try {
      final response = await http
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(timeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return const BackendNotificationResult(
          success: true,
          message: 'Sent successfully.',
        );
      }

      if (kDebugMode) {
        debugPrint(
          '[BackendNotificationService] Request failed with status '
          '${response.statusCode}.',
        );
      }
      return const BackendNotificationResult(
        success: false,
        message: _genericErrorMessage,
      );
    } catch (_) {
      if (kDebugMode) {
        debugPrint('[BackendNotificationService] Connection error occurred.');
      }
      return const BackendNotificationResult(
        success: false,
        message: _genericErrorMessage,
      );
    }
  }
}
