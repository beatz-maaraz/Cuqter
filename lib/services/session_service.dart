import 'dart:io';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cuqter/services/biometric_service.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Result returned when verifying a new-device OTP code.
enum VerificationResult { valid, invalid, expired, maxAttempts }

class SessionService {
  static const String _deviceIdKey = 'local_device_id';
  static const String _pendingVerificationUidKey = 'pending_verification_uid';
  static const String _verificationModeKey = 'pending_verification_mode';
  static const String verificationModePin = 'two_step_pin';
  static const String verificationModeOtp = 'otp';
  static const int maxVerificationAttempts = 5;
  static const Duration verificationCodeTtl = Duration(minutes: 5);
  static bool isLocalSignOutInProgress = false;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  static String? _cachedDeviceId;

  /// Retrieves or generates a persistent unique ID for this app installation
  Future<String> getDeviceId() async {
    if (_cachedDeviceId != null) return _cachedDeviceId!;

    final prefs = await SharedPreferences.getInstance();
    String? deviceId = prefs.getString(_deviceIdKey);

    if (deviceId == null) {
      deviceId = const Uuid().v4();
      await prefs.setString(_deviceIdKey, deviceId);
    }

    _cachedDeviceId = deviceId;
    return deviceId;
  }

  /// Helper to get human readable device info (model and OS version)
  Future<Map<String, String>> getDeviceMetadata() async {
    final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
    String model = 'Unknown Device';
    String os = 'Unknown OS';

    try {
      if (kIsWeb) {
        final webInfo = await deviceInfo.webBrowserInfo;
        model = '${webInfo.browserName.name} Browser';
        os = 'Web (${webInfo.platform ?? "Online"})';
      } else if (Platform.isAndroid) {
        final androidInfo = await deviceInfo.androidInfo;
        model = '${androidInfo.brand} ${androidInfo.model}'.trim();
        os = 'Android ${androidInfo.version.release}';
      } else if (Platform.isIOS) {
        final iosInfo = await deviceInfo.iosInfo;
        model = iosInfo.name;
        os = '${iosInfo.systemName} ${iosInfo.systemVersion}';
      } else if (Platform.isWindows) {
        final windowsInfo = await deviceInfo.windowsInfo;
        model = windowsInfo.computerName.isNotEmpty
            ? windowsInfo.computerName
            : 'Windows PC';
        os = 'Windows';
      } else if (Platform.isMacOS) {
        final macInfo = await deviceInfo.macOsInfo;
        model = macInfo.computerName.isNotEmpty ? macInfo.computerName : 'Mac';
        os = 'macOS ${macInfo.osRelease}';
      } else if (Platform.isLinux) {
        final linuxInfo = await deviceInfo.linuxInfo;
        model = linuxInfo.name;
        os = 'Linux';
      }
    } catch (e) {
      debugPrint('Error getting device metadata: $e');
    }

    return {'model': model, 'os': os};
  }

  /// Retrieves the current FCM token
  Future<String?> getFcmToken() async {
    try {
      if (kIsWeb) {
        return await FirebaseMessaging.instance.getToken(
          vapidKey:
              "BF8MsbUwKvQ6TuATaIWu3j5V_g8vnZ5OjrRYvcHDmBlZaRvC6lqpqw0Q5At0Rj0WLq9mUjTXVfmbZbOhFPUliGg",
        );
      } else {
        return await FirebaseMessaging.instance.getToken();
      }
    } catch (e) {
      debugPrint('Error fetching FCM token in SessionService: $e');
      return null;
    }
  }

  /// Tracks active device on login / app startup under users/{uid}/devices/{deviceId}
  Future<void> recordLoginSession(
    String uid, {
    bool trustIfFirst = true,
  }) async {
    try {
      final deviceId = await getDeviceId();
      final metadata = await getDeviceMetadata();
      final fcmToken = await getFcmToken();

      final deviceRef = _firestore
          .collection('users')
          .doc(uid)
          .collection('devices')
          .doc(deviceId);

      final docSnapshot = await deviceRef.get();
      final isNewDevice = !docSnapshot.exists;

      bool hasOtherDevices = false;
      if (isNewDevice && trustIfFirst) {
        final existing = await _firestore
            .collection('users')
            .doc(uid)
            .collection('devices')
            .limit(2)
            .get();
        hasOtherDevices = existing.docs.any((d) => d.id != deviceId);
      }

      final deviceData = <String, dynamic>{
        'deviceId': deviceId,
        'deviceModel': metadata['model'] ?? 'Unknown Device',
        'deviceName': metadata['model'] ?? 'Unknown Device',
        'deviceOs': metadata['os'] ?? 'Unknown OS',
        'osVersion': metadata['os'] ?? 'Unknown OS',
        'fcmToken': fcmToken ?? '',
        'loginTimestamp': FieldValue.serverTimestamp(),
        'lastActive': FieldValue.serverTimestamp(),
        'isCurrent': true,
      };

      if (isNewDevice && trustIfFirst && !hasOtherDevices) {
        deviceData['isTrusted'] = true;
        deviceData['isVerified'] = true;
        deviceData['isPendingVerification'] = false;
      }

      // Store in users/{uid}/devices/{deviceId}
      await deviceRef.set(deviceData, SetOptions(merge: true));

      // Also mirror to users/{uid}/sessions/{deviceId} for backwards compatibility
      await _firestore
          .collection('users')
          .doc(uid)
          .collection('sessions')
          .doc(deviceId)
          .set(deviceData, SetOptions(merge: true));

      // If a new device has logged in, trigger login alert push notification to other devices
      if (isNewDevice && hasOtherDevices) {
        await _sendLoginAlertToOtherDevices(
          uid: uid,
          currentDeviceId: deviceId,
          deviceModel: metadata['model'] ?? 'Unknown Device',
          deviceOs: metadata['os'] ?? 'Unknown OS',
        );
      }
    } catch (e) {
      debugPrint('Failed to record login session: $e');
    }
  }

  String _generateOtpCode() {
    final random = Random.secure();
    return (100000 + random.nextInt(900000)).toString();
  }

  /// Checks whether Two-Step Verification is enabled for the user on sign-in.
  ///
  /// - Only if `twoStepVerificationEnabled == true` does this flag the session
  ///   as pending verification (using the user's 6-digit Security PIN when
  ///   `twoStepPinHash` is set, or an OTP challenge otherwise) and return `true`.
  /// - If Two-Step Verification is disabled, clears any pending verification,
  ///   records the login session, and returns `false` so access is granted
  ///   directly after post-login data loading.
  Future<bool> checkAndPrepareDeviceSession(String uid) async {
    try {
      final userRef = _firestore.collection('users').doc(uid);
      final userDoc = await userRef.get();
      final userData = userDoc.data();
      final bool twoStepEnabled =
          userData?['twoStepVerificationEnabled'] == true;

      if (!twoStepEnabled) {
        await BiometricService.syncTwoStepLocalCache(enabled: false);
        await clearPendingVerification();
        await recordLoginSession(uid, trustIfFirst: true);
        return false;
      }

      final String remotePinHash = (userData?['twoStepPinHash'] ?? '')
          .toString()
          .trim();

      if (remotePinHash.isNotEmpty) {
        await BiometricService.syncTwoStepLocalCache(
          enabled: true,
          pinHash: remotePinHash,
        );
        await createPendingTwoStepVerification(uid);
      } else {
        await createPendingVerification(uid);
      }
      return true;
    } catch (e) {
      debugPrint('Two-step check failed: $e');
      // Fail open on transient network errors so valid users aren't locked out.
      return false;
    }
  }

  /// Flags the current device session as pending Two-Step Security PIN check.
  Future<void> createPendingTwoStepVerification(String uid) async {
    final deviceId = await getDeviceId();
    final metadata = await getDeviceMetadata();
    final fcmToken = await getFcmToken();

    final deviceData = <String, dynamic>{
      'deviceId': deviceId,
      'deviceModel': metadata['model'] ?? 'Unknown Device',
      'deviceName': metadata['model'] ?? 'Unknown Device',
      'deviceOs': metadata['os'] ?? 'Unknown OS',
      'osVersion': metadata['os'] ?? 'Unknown OS',
      'fcmToken': fcmToken ?? '',
      'loginTimestamp': FieldValue.serverTimestamp(),
      'lastActive': FieldValue.serverTimestamp(),
      'isCurrent': true,
      'isVerified': false,
      'isPendingVerification': true,
      'verificationMode': verificationModePin,
      'verificationAttempts': 0,
    };

    await _firestore
        .collection('users')
        .doc(uid)
        .collection('devices')
        .doc(deviceId)
        .set(deviceData, SetOptions(merge: true));

    await _firestore
        .collection('users')
        .doc(uid)
        .collection('sessions')
        .doc(deviceId)
        .set(deviceData, SetOptions(merge: true));

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pendingVerificationUidKey, uid);
    await prefs.setString(_verificationModeKey, verificationModePin);
  }

  /// Returns the active verification mode (`two_step_pin` or `otp`).
  Future<String> getVerificationMode(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final localMode = prefs.getString(_verificationModeKey);
      if (localMode != null && localMode.isNotEmpty) {
        return localMode;
      }
      final deviceId = await getDeviceId();
      final doc = await _firestore
          .collection('users')
          .doc(uid)
          .collection('devices')
          .doc(deviceId)
          .get();
      final remoteMode = doc.data()?['verificationMode']?.toString();
      if (remoteMode == verificationModePin) return verificationModePin;
    } catch (_) {}
    return verificationModeOtp;
  }

  /// Creates or refreshes a pending verification OTP challenge for this device.
  Future<String> createPendingVerification(String uid) async {
    final deviceId = await getDeviceId();
    final metadata = await getDeviceMetadata();
    final fcmToken = await getFcmToken();
    final otpCode = _generateOtpCode();
    final expiresAt = DateTime.now().add(verificationCodeTtl);

    final deviceData = <String, dynamic>{
      'deviceId': deviceId,
      'deviceModel': metadata['model'] ?? 'Unknown Device',
      'deviceName': metadata['model'] ?? 'Unknown Device',
      'deviceOs': metadata['os'] ?? 'Unknown OS',
      'osVersion': metadata['os'] ?? 'Unknown OS',
      'fcmToken': fcmToken ?? '',
      'loginTimestamp': FieldValue.serverTimestamp(),
      'lastActive': FieldValue.serverTimestamp(),
      'isCurrent': true,
      'isTrusted': false,
      'isVerified': false,
      'isPendingVerification': true,
      'verificationCode': otpCode,
      'verificationExpiresAt': Timestamp.fromDate(expiresAt),
      'verificationAttempts': 0,
    };

    await _firestore
        .collection('users')
        .doc(uid)
        .collection('devices')
        .doc(deviceId)
        .set(deviceData, SetOptions(merge: true));

    await _firestore
        .collection('users')
        .doc(uid)
        .collection('sessions')
        .doc(deviceId)
        .set(deviceData, SetOptions(merge: true));

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pendingVerificationUidKey, uid);
    await prefs.setString(_verificationModeKey, verificationModeOtp);

    await _sendLoginAlertToOtherDevices(
      uid: uid,
      currentDeviceId: deviceId,
      deviceModel: metadata['model'] ?? 'Unknown Device',
      deviceOs: metadata['os'] ?? 'Unknown OS',
      verificationCode: otpCode,
    );

    return otpCode;
  }

  /// Returns `true` if this session is currently flagged pending verification.
  Future<bool> isPendingVerification(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_pendingVerificationUidKey) == uid) {
        return true;
      }
      final deviceId = await getDeviceId();
      final doc = await _firestore
          .collection('users')
          .doc(uid)
          .collection('devices')
          .doc(deviceId)
          .get();
      return doc.data()?['isPendingVerification'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Verifies the submitted OTP code against the pending challenge in Firestore.
  Future<VerificationResult> verifyCode(String uid, String inputCode) async {
    final deviceId = await getDeviceId();
    final deviceRef = _firestore
        .collection('users')
        .doc(uid)
        .collection('devices')
        .doc(deviceId);

    final doc = await deviceRef.get();
    final data = doc.data();
    if (data == null) return VerificationResult.expired;

    final int attempts = (data['verificationAttempts'] as int?) ?? 0;
    if (attempts >= maxVerificationAttempts) {
      return VerificationResult.maxAttempts;
    }

    final String mode = (data['verificationMode'] ?? verificationModeOtp)
        .toString();
    if (mode == verificationModePin) {
      final userDoc = await _firestore.collection('users').doc(uid).get();
      final expectedHash = (userDoc.data()?['twoStepPinHash'] ?? '')
          .toString()
          .trim();
      final inputHash = BiometricService.hashPin(inputCode);
      if (expectedHash.isNotEmpty && inputHash == expectedHash) {
        return VerificationResult.valid;
      }
      final nextAttempts = attempts + 1;
      await deviceRef.set({
        'verificationAttempts': nextAttempts,
      }, SetOptions(merge: true));
      return nextAttempts >= maxVerificationAttempts
          ? VerificationResult.maxAttempts
          : VerificationResult.invalid;
    }

    final expiresAt = data['verificationExpiresAt'] as Timestamp?;
    if (expiresAt == null || DateTime.now().isAfter(expiresAt.toDate())) {
      return VerificationResult.expired;
    }

    final expectedCode = (data['verificationCode'] ?? '').toString().trim();
    if (expectedCode.isNotEmpty && inputCode.trim() == expectedCode) {
      return VerificationResult.valid;
    }

    final nextAttempts = attempts + 1;
    await deviceRef.set({
      'verificationAttempts': nextAttempts,
    }, SetOptions(merge: true));

    if (nextAttempts >= maxVerificationAttempts) {
      return VerificationResult.maxAttempts;
    }
    return VerificationResult.invalid;
  }

  /// Marks the current device session as verified and optionally trusted.
  Future<void> markDeviceVerified(
    String uid, {
    required bool trustDevice,
  }) async {
    final deviceId = await getDeviceId();
    final updateData = <String, dynamic>{
      'isPendingVerification': false,
      'isVerified': true,
      'isTrusted': trustDevice,
      'verifiedAt': FieldValue.serverTimestamp(),
      'lastActive': FieldValue.serverTimestamp(),
      'verificationCode': FieldValue.delete(),
      'verificationExpiresAt': FieldValue.delete(),
      'verificationAttempts': FieldValue.delete(),
    };

    await Future.wait([
      _firestore
          .collection('users')
          .doc(uid)
          .collection('devices')
          .doc(deviceId)
          .set(updateData, SetOptions(merge: true)),
      _firestore
          .collection('users')
          .doc(uid)
          .collection('sessions')
          .doc(deviceId)
          .set(updateData, SetOptions(merge: true)),
      clearPendingVerification(),
    ]);
  }

  /// Returns how many verification attempts remain for the active challenge.
  Future<int> getRemainingAttempts(String uid) async {
    try {
      final deviceId = await getDeviceId();
      final doc = await _firestore
          .collection('users')
          .doc(uid)
          .collection('devices')
          .doc(deviceId)
          .get();
      final used = (doc.data()?['verificationAttempts'] as int?) ?? 0;
      return (maxVerificationAttempts - used).clamp(0, maxVerificationAttempts);
    } catch (_) {
      return maxVerificationAttempts;
    }
  }

  Future<void> clearPendingVerification() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_pendingVerificationUidKey);
      await prefs.remove(_verificationModeKey);
    } catch (_) {}
  }

  /// Sends login alert notification to other existing device tokens
  Future<void> _sendLoginAlertToOtherDevices({
    required String uid,
    required String currentDeviceId,
    required String deviceModel,
    required String deviceOs,
    String? verificationCode,
  }) async {
    try {
      final devicesSnapshot = await _firestore
          .collection('users')
          .doc(uid)
          .collection('devices')
          .get();

      final otherTokens = <String>[];
      for (final doc in devicesSnapshot.docs) {
        if (doc.id != currentDeviceId) {
          final token = doc.data()['fcmToken']?.toString();
          if (token != null && token.isNotEmpty) {
            otherTokens.add(token);
          }
        }
      }

      final notificationId =
          'login_alert_${currentDeviceId}_${DateTime.now().millisecondsSinceEpoch}';

      final alertTitle = verificationCode != null
          ? 'Security Alert: Verification Code'
          : 'Security Alert: New Login';
      final alertBody = verificationCode != null
          ? 'New login from $deviceModel ($deviceOs). Code: $verificationCode'
          : 'New login detected from $deviceModel ($deviceOs)';

      // Write notification record to Firestore
      await _firestore.collection('notifications').doc(notificationId).set({
        'notificationId': notificationId,
        'type': 'login_alert',
        'senderId': 'system',
        'senderName': 'Security Alert',
        'senderProfilePic': '',
        'receiverId': uid,
        'title': alertTitle,
        'body': alertBody,
        'timestamp': FieldValue.serverTimestamp(),
        'isRead': false,
        'deviceId': currentDeviceId,
        'deviceModel': deviceModel,
        'deviceOs': deviceOs,
        'targetTokens': otherTokens,
        if (verificationCode != null) 'requiresVerification': true,
      });

      if (kDebugMode) {
        print(
          'Login alert generated for $uid. Other device tokens notified: ${otherTokens.length}',
        );
      }
    } catch (e) {
      debugPrint('Error sending login alert: $e');
    }
  }

  /// Deletes a specific device session (used for remote logout)
  Future<void> logoutDevice(String uid, String targetDeviceId) async {
    try {
      await Future.wait([
        _firestore
            .collection('users')
            .doc(uid)
            .collection('devices')
            .doc(targetDeviceId)
            .delete(),
        _firestore
            .collection('users')
            .doc(uid)
            .collection('sessions')
            .doc(targetDeviceId)
            .delete(),
      ]);
    } catch (e) {
      debugPrint('Failed to delete session: $e');
    }
  }

  /// Deletes all devices except current device
  Future<void> logoutAllOtherDevices(String uid) async {
    try {
      final currentDeviceId = await getDeviceId();
      final devicesSnapshot = await _firestore
          .collection('users')
          .doc(uid)
          .collection('devices')
          .get();

      for (final doc in devicesSnapshot.docs) {
        if (doc.id != currentDeviceId) {
          await logoutDevice(uid, doc.id);
        }
      }
    } catch (e) {
      debugPrint('Failed to logout all other devices: $e');
    }
  }

  /// Deletes the current device's session during explicit local logout
  Future<void> removeCurrentSession() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return;

      final deviceId = await getDeviceId();
      await logoutDevice(user.uid, deviceId);
    } catch (e) {
      debugPrint('Failed to remove current session: $e');
    }
  }

  /// Clears local session cache
  Future<void> clearLocalSession() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('cached_profile_name');
      await prefs.remove('cached_profile_username');
      await prefs.remove('cached_profile_bio');
      await prefs.remove('cached_profile_pic');
      await prefs.remove(_pendingVerificationUidKey);
    } catch (_) {}
  }
}
