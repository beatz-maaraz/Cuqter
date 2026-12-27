import 'dart:async';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Remote Config parameter keys — must match the Firebase Console template.
class _Keys {
  static const latestVersion =
      'latest_version'; // String e.g. "1.6.0" or "1.6.0+10"
  static const minVersion =
      'min_version'; // Optional String minimum required version
  static const minimumVersion =
      'minimum_version'; // Optional alias for min_version
  static const downloadUrl = 'download_url'; // String direct APK / page URL
  static const updateUrl = 'update_url'; // String alternative key name
  static const releaseNotes = 'release_notes'; // String changelog text
  static const forceUpdate =
      'force_update'; // Boolean or String ("true"/"false")
}

class UpdateService {
  static FirebaseRemoteConfig? _rc;
  static bool _defaultsApplied = false;
  static Future<UpdateInfo?>? _inflightCheck;

  static bool get _supportsRealTimeConfig {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  static Future<FirebaseRemoteConfig> _getConfiguredInstance({
    required bool forceRefresh,
  }) async {
    final rc = _rc ??= FirebaseRemoteConfig.instance;
    await rc.ensureInitialized();

    if (!_defaultsApplied) {
      await rc.setDefaults(const <String, dynamic>{
        _Keys.latestVersion: '',
        _Keys.minVersion: '',
        _Keys.minimumVersion: '',
        _Keys.downloadUrl: '',
        _Keys.updateUrl: '',
        _Keys.releaseNotes: '',
        _Keys.forceUpdate: false,
      });
      _defaultsApplied = true;
    }

    await rc.setConfigSettings(
      RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 12),
        minimumFetchInterval: forceRefresh
            ? Duration.zero
            : (kDebugMode ? Duration.zero : const Duration(minutes: 15)),
      ),
    );
    return rc;
  }

  /// Fetches the live `release_notes` string from Firebase Remote Config,
  /// activating any cached/fresh config safely. Returns an empty string on
  /// web or when unavailable.
  static Future<String> getReleaseNotes({bool forceRefresh = false}) async {
    if (kIsWeb) return '';
    try {
      final rc = await _getConfiguredInstance(forceRefresh: forceRefresh);
      try {
        await rc.activate();
      } catch (_) {}
      try {
        await rc.fetchAndActivate();
      } catch (e) {
        debugPrint('[UpdateService] release_notes fetch fallback to cache: $e');
      }
      return rc.getString(_Keys.releaseNotes).trim();
    } catch (e) {
      debugPrint('[UpdateService] getReleaseNotes error: $e');
      return '';
    }
  }

  /// Fetches and activates Remote Config (falling back to any already-fetched
  /// values if offline or throttled), then compares [latest_version] against
  /// the installed version.
  static Future<UpdateInfo?> checkForUpdate({bool forceRefresh = false}) {
    if (!forceRefresh && _inflightCheck != null) {
      return _inflightCheck!;
    }
    final future = _performCheckForUpdate(forceRefresh: forceRefresh);
    _inflightCheck = future;
    return future.whenComplete(() {
      if (identical(_inflightCheck, future)) {
        _inflightCheck = null;
      }
    });
  }

  static Future<UpdateInfo?> _performCheckForUpdate({
    required bool forceRefresh,
  }) async {
    if (kIsWeb) {
      debugPrint('[UpdateService] Skipping Remote Config check on web.');
      return null;
    }

    try {
      final rc = await _getConfiguredInstance(forceRefresh: forceRefresh);

      // Activate any previously fetched config first, then attempt fresh fetch.
      try {
        await rc.activate();
      } catch (e) {
        debugPrint('[UpdateService] Initial activate skipped: $e');
      }

      try {
        final activated = await rc.fetchAndActivate();
        debugPrint('[UpdateService] fetchAndActivate -> activated=$activated');
      } catch (e) {
        debugPrint(
          '[UpdateService] Remote fetch failed, using cached config: $e',
        );
      }

      return await _evaluateCurrentConfig(rc);
    } catch (e, st) {
      debugPrint('[UpdateService] ERROR: $e\n$st');
      return null;
    }
  }

  /// Subscribes to live Firebase Remote Config updates on supported platforms
  /// so newly published templates take effect immediately while the app runs.
  static StreamSubscription<RemoteConfigUpdate>? listenForUpdates(
    void Function(UpdateInfo info) onUpdateAvailable,
  ) {
    if (!_supportsRealTimeConfig) return null;

    try {
      final rc = _rc ??= FirebaseRemoteConfig.instance;
      return rc.onConfigUpdated.listen(
        (event) async {
          try {
            await rc.activate();
            final info = await _evaluateCurrentConfig(rc);
            if (info != null) {
              onUpdateAvailable(info);
            }
          } catch (e) {
            debugPrint('[UpdateService] onConfigUpdated activate error: $e');
          }
        },
        onError: (Object error) {
          debugPrint('[UpdateService] onConfigUpdated stream error: $error');
        },
      );
    } catch (e) {
      debugPrint('[UpdateService] Real-time Remote Config unavailable: $e');
      return null;
    }
  }

  static Future<UpdateInfo?> _evaluateCurrentConfig(
    FirebaseRemoteConfig rc,
  ) async {
    final latestVersion = rc.getString(_Keys.latestVersion).trim();
    String downloadUrl = rc.getString(_Keys.downloadUrl).trim();
    if (downloadUrl.isEmpty) {
      downloadUrl = rc.getString(_Keys.updateUrl).trim();
    }
    final releaseNotes = rc.getString(_Keys.releaseNotes).trim();
    final minVersion = _firstNonEmpty(
      rc.getString(_Keys.minVersion),
      rc.getString(_Keys.minimumVersion),
    );
    bool forceUpdate = parseForceUpdateFlag(
      stringValue: rc.getString(_Keys.forceUpdate),
      boolValue: rc.getBool(_Keys.forceUpdate),
    );

    debugPrint('[UpdateService] latestVersion="$latestVersion"');
    debugPrint('[UpdateService] downloadUrl="$downloadUrl"');
    debugPrint('[UpdateService] forceUpdate=$forceUpdate');

    if (latestVersion.isEmpty) {
      debugPrint(
        '[UpdateService] latest_version is empty — skipping update check.',
      );
      return null;
    }
    if (downloadUrl.isEmpty) {
      debugPrint(
        '[UpdateService] Both download_url and update_url are empty — skipping update check.',
      );
      return null;
    }

    final packageInfo = await PackageInfo.fromPlatform();
    final currentVersion = packageInfo.version.trim();
    final localBuild = int.tryParse(packageInfo.buildNumber.trim());
    debugPrint(
      '[UpdateService] currentVersion="$currentVersion" ($localBuild)',
    );

    if (minVersion.isNotEmpty &&
        isVersionNewer(minVersion, currentVersion, localBuild: localBuild)) {
      forceUpdate = true;
    }

    if (isVersionNewer(latestVersion, currentVersion, localBuild: localBuild)) {
      debugPrint(
        '[UpdateService] Update available: $currentVersion -> $latestVersion',
      );
      return UpdateInfo(
        currentVersion: currentVersion,
        latestVersion: latestVersion,
        downloadUrl: downloadUrl,
        releaseNotes: releaseNotes,
        forceUpdate: forceUpdate,
      );
    }

    debugPrint('[UpdateService] App is up to date.');
    return null;
  }

  static String _firstNonEmpty(String a, String b) {
    final trimmedA = a.trim();
    return trimmedA.isNotEmpty ? trimmedA : b.trim();
  }

  /// Parses boolean flags stored either as native Remote Config booleans or as
  /// string values ("true", "1", "yes") from Firebase Console.
  @visibleForTesting
  static bool parseForceUpdateFlag({
    String? stringValue,
    bool boolValue = false,
  }) {
    final normalized = (stringValue ?? '').trim().toLowerCase();
    if (normalized == 'true' || normalized == '1' || normalized == 'yes') {
      return true;
    }
    if (normalized == 'false' || normalized == '0' || normalized == 'no') {
      return false;
    }
    return boolValue;
  }

  /// Returns true when [remote] is strictly newer than [local].
  /// Compares 3-segment semver (`major.minor.patch`) and optional `+build`
  /// numbers when semver segments match and a remote build number is present.
  @visibleForTesting
  static bool isVersionNewer(String remote, String local, {int? localBuild}) {
    final r = _parseVersion(remote);
    final l = _parseVersion(local, fallbackBuild: localBuild);

    for (int i = 0; i < 3; i++) {
      if (r.segments[i] > l.segments[i]) return true;
      if (r.segments[i] < l.segments[i]) return false;
    }

    if (r.build != null && l.build != null) {
      return r.build! > l.build!;
    }
    return false;
  }

  static ({List<int> segments, int? build}) _parseVersion(
    String raw, {
    int? fallbackBuild,
  }) {
    String clean = raw.trim();
    if (clean.toLowerCase().startsWith('v')) {
      clean = clean.substring(1).trim();
    }

    int? parsedBuild = fallbackBuild;
    final plusIdx = clean.indexOf('+');
    if (plusIdx != -1) {
      final buildStr = clean.substring(plusIdx + 1).split('-')[0].trim();
      parsedBuild = int.tryParse(buildStr) ?? parsedBuild;
      clean = clean.substring(0, plusIdx).trim();
    }

    clean = clean.split('-')[0].trim();
    final parts = clean
        .split('.')
        .map((s) => int.tryParse(s.trim()) ?? 0)
        .toList();
    while (parts.length < 3) {
      parts.add(0);
    }

    return (segments: parts.take(3).toList(), build: parsedBuild);
  }
}

class UpdateInfo {
  final String currentVersion;
  final String latestVersion;
  final String downloadUrl;
  final String releaseNotes;
  final bool forceUpdate;

  const UpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.downloadUrl,
    required this.releaseNotes,
    required this.forceUpdate,
  });
}
