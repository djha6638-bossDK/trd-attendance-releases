import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/data/cache/key_value_store.dart';
import 'package:staff_attendance/services/update_service.dart';

void main() {
  group('version comparison', () {
    test('newer patch, minor and major versions win', () {
      expect(UpdateReleaseInfo.isNewerThan('0.4.1', '0.4.0'), isTrue);
      expect(UpdateReleaseInfo.isNewerThan('0.5.0', '0.4.9'), isTrue);
      expect(UpdateReleaseInfo.isNewerThan('1.0.0', '0.9.9'), isTrue);
      expect(UpdateReleaseInfo.isNewerThan('0.10.0', '0.9.9'), isTrue);
    });

    test('same or older versions are not newer', () {
      expect(UpdateReleaseInfo.isNewerThan('0.4.0', '0.4.0'), isFalse);
      expect(UpdateReleaseInfo.isNewerThan('0.3.9', '0.4.0'), isFalse);
      expect(UpdateReleaseInfo.compareVersions('0.4', '0.4.0'), 0);
      expect(UpdateReleaseInfo.compareVersions('2.0', '10.0'), isNegative);
    });
  });

  group('GitHub release parsing', () {
    Map<String, dynamic> releaseJson() => {
      'tag_name': 'v0.5.0',
      'name': 'TRD Attendance v0.5.0',
      'published_at': '2026-12-20T10:00:00Z',
      'assets': [
        {
          'name': 'notes.txt',
          'browser_download_url': 'https://example.com/notes.txt',
          'size': 10,
        },
        {
          'name': 'TRD-Attendance-v0.5.0.apk',
          'browser_download_url':
              'https://example.com/TRD-Attendance-v0.5.0.apk',
          'size': 59600000,
        },
      ],
    };

    test('parses version, asset url and size', () {
      final info = UpdateReleaseInfo.fromGithubJson(releaseJson());

      expect(info, isNotNull);
      expect(info!.version, '0.5.0');
      expect(info.tag, 'v0.5.0');
      expect(info.apkFileName, 'TRD-Attendance-v0.5.0.apk');
      expect(info.apkUrl, 'https://example.com/TRD-Attendance-v0.5.0.apk');
      expect(info.apkSizeBytes, 59600000);
    });

    test('returns null when there is no APK asset', () {
      final json = releaseJson();
      json['assets'] = [
        {
          'name': 'notes.txt',
          'browser_download_url': 'https://example.com/notes.txt',
          'size': 10,
        },
      ];

      expect(UpdateReleaseInfo.fromGithubJson(json), isNull);
    });

    test('returns null without a tag', () {
      final json = releaseJson();
      json.remove('tag_name');

      expect(UpdateReleaseInfo.fromGithubJson(json), isNull);
    });
  });

  test('clearDismissal removes a previous dismissal', () async {
    final service = UpdateService(InMemoryKeyValueStore());

    await service.dismiss('0.5.0');
    expect(await service.isDismissed('0.5.0'), isTrue);
    await service.clearDismissal('0.5.0');
    expect(await service.isDismissed('0.5.0'), isFalse);
  });

  test('dismissed versions are remembered per version', () async {
    final service = UpdateService(InMemoryKeyValueStore());

    expect(await service.isDismissed('0.5.0'), isFalse);
    await service.dismiss('0.5.0');
    expect(await service.isDismissed('0.5.0'), isTrue);
    expect(await service.isDismissed('0.6.0'), isFalse);
  });
}
