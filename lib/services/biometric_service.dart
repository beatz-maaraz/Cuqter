import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BiometricService {
  static final LocalAuthentication _auth = LocalAuthentication();

  static bool isAuthenticating = false;
  static bool? _cachedAppLockEnabled;

  static const String _timeoutKey = 'app_lock_timeout_seconds';
  static const String _pinHashKey = 'two_step_pin_hash';
  static const String _twoStepEnabledKey = 'two_step_verification_enabled';

  static Future<bool> isBiometricsAvailable() async {
    try {
      final bool canAuthenticateWithBiometrics = await _auth.canCheckBiometrics;
      final bool canAuthenticate =
          canAuthenticateWithBiometrics || await _auth.isDeviceSupported();
      return canAuthenticate;
    } catch (e) {
      debugPrint('Error checking biometrics availability: $e');
      return false;
    }
  }

  static Future<bool> authenticate({
    String reason = 'Please authenticate to unlock Cuqter',
  }) async {
    isAuthenticating = true;
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
    } on PlatformException catch (e) {
      debugPrint('Biometric authentication error: $e');
      if (e.code == 'NotAvailable' || e.code == 'NotEnrolled') {
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Unexpected error during authentication: $e');
      return false;
    } finally {
      isAuthenticating = false;
    }
  }

  static bool get appLockEnabled => _cachedAppLockEnabled ?? false;

  static Future<bool> isAppLockEnabled() async {
    if (_cachedAppLockEnabled != null) {
      return _cachedAppLockEnabled!;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      _cachedAppLockEnabled = prefs.getBool('app_lock_enabled') ?? false;
      return _cachedAppLockEnabled!;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setAppLockEnabled(bool enabled) async {
    _cachedAppLockEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('app_lock_enabled', enabled);
  }

  static Future<int> getAppLockTimeoutSeconds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt(_timeoutKey) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> setAppLockTimeoutSeconds(int seconds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_timeoutKey, seconds);
  }

  static Future<bool> isTwoStepVerificationEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_twoStepEnabledKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static String hashPin(String pin) =>
      sha256.convert(utf8.encode(pin.trim())).toString();

  static Future<void> setTwoStepVerificationPin(String pin) async {
    final hash = hashPin(pin);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pinHashKey, hash);
    await prefs.setBool(_twoStepEnabledKey, true);
  }

  static Future<bool> verifySecurityPin(String pin) async {
    final inputHash = hashPin(pin);
    final prefs = await SharedPreferences.getInstance();
    final storedHash = prefs.getString(_pinHashKey);
    return storedHash != null && storedHash == inputHash;
  }

  static Future<void> syncTwoStepLocalCache({
    required bool enabled,
    String? pinHash,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_twoStepEnabledKey, enabled);
    if (enabled && pinHash != null && pinHash.isNotEmpty) {
      await prefs.setString(_pinHashKey, pinHash);
    } else if (!enabled) {
      await prefs.remove(_pinHashKey);
    }
  }

  static Future<void> disableTwoStepVerification() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pinHashKey);
    await prefs.setBool(_twoStepEnabledKey, false);
  }
}
