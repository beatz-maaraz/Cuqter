import 'package:cuqter/services/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UpdateService version comparison', () {
    test('detects newer semver versions and ignores older ones', () {
      expect(UpdateService.isVersionNewer('1.6.0', '1.5.105'), isTrue);
      expect(UpdateService.isVersionNewer('v1.5.106', '1.5.105'), isTrue);
      expect(UpdateService.isVersionNewer('1.3.155', '1.5.105'), isFalse);
      expect(UpdateService.isVersionNewer('1.5.105', '1.5.105'), isFalse);
    });

    test('compares optional +build suffixes accurately', () {
      expect(
        UpdateService.isVersionNewer('1.5.105+10', '1.5.105', localBuild: 9),
        isTrue,
      );
      expect(
        UpdateService.isVersionNewer('1.5.105+9', '1.5.105', localBuild: 9),
        isFalse,
      );
      expect(
        UpdateService.isVersionNewer('1.5.105', '1.5.105', localBuild: 9),
        isFalse,
      );
    });
  });

  group('UpdateService force_update flag parsing', () {
    test('supports both string and boolean Remote Config values', () {
      expect(
        UpdateService.parseForceUpdateFlag(stringValue: 'true', boolValue: false),
        isTrue,
      );
      expect(
        UpdateService.parseForceUpdateFlag(stringValue: 'YES', boolValue: false),
        isTrue,
      );
      expect(
        UpdateService.parseForceUpdateFlag(stringValue: 'false', boolValue: true),
        isFalse,
      );
      expect(
        UpdateService.parseForceUpdateFlag(stringValue: '', boolValue: true),
        isTrue,
      );
    });
  });
}
