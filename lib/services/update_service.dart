import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../core/app_constants.dart';
import '../data/cache/key_value_store.dart';

/// A published GitHub release that carries a downloadable APK newer than
/// the installed build.
class UpdateReleaseInfo {
  const UpdateReleaseInfo({
    required this.version,
    required this.tag,
    required this.apkUrl,
    required this.apkFileName,
    this.apkSizeBytes,
    this.releaseName,
    this.publishedAt,
  });

  /// Version without the leading `v`, e.g. `0.4.1`.
  final String version;
  final String tag;
  final String apkUrl;
  final String apkFileName;
  final int? apkSizeBytes;
  final String? releaseName;
  final DateTime? publishedAt;

  /// Parses a GitHub "latest release" API response. Returns null when the
  /// payload has no usable APK asset. Prefers an asset whose name starts
  /// with `TRD-Attendance`.
  static UpdateReleaseInfo? fromGithubJson(Map<String, dynamic> json) {
    final tag = (json['tag_name'] ?? '').toString().trim();
    if (tag.isEmpty) {
      return null;
    }
    final version = (tag.startsWith('v') || tag.startsWith('V'))
        ? tag.substring(1)
        : tag;

    final assets = json['assets'];
    if (assets is! List) {
      return null;
    }
    Map<String, dynamic>? chosen;
    for (final asset in assets) {
      if (asset is! Map) {
        continue;
      }
      final map = Map<String, dynamic>.from(asset);
      final name = (map['name'] ?? '').toString();
      if (!name.toLowerCase().endsWith('.apk')) {
        continue;
      }
      if (name.startsWith('TRD-Attendance')) {
        chosen = map;
        break;
      }
      chosen ??= map;
    }
    if (chosen == null) {
      return null;
    }
    final url = (chosen['browser_download_url'] ?? '').toString();
    if (url.isEmpty) {
      return null;
    }
    final size = chosen['size'];
    return UpdateReleaseInfo(
      version: version,
      tag: tag,
      apkUrl: url,
      apkFileName: (chosen['name'] ?? 'update.apk').toString(),
      apkSizeBytes: size is num ? size.toInt() : null,
      releaseName: json['name']?.toString(),
      publishedAt: DateTime.tryParse(json['published_at']?.toString() ?? ''),
    );
  }

  static bool isNewerThan(String version, String current) =>
      compareVersions(version, current) > 0;

  /// Numeric dotted-version comparison (`0.10.0` > `0.9.9`). Missing or
  /// non-numeric parts count as 0. Returns > 0 when [a] is newer than [b].
  static int compareVersions(String a, String b) {
    List<int> parts(String value) =>
        value.split('.').map((part) => int.tryParse(part.trim()) ?? 0).toList();
    final left = parts(a);
    final right = parts(b);
    final length = left.length > right.length ? left.length : right.length;
    for (var i = 0; i < length; i++) {
      final x = i < left.length ? left[i] : 0;
      final y = i < right.length ? right[i] : 0;
      if (x != y) {
        return x.compareTo(y);
      }
    }
    return 0;
  }
}

/// Checks GitHub Releases for a newer APK, downloads it on the phone and
/// hands it to the Android installer.
///
/// Every failure path is silent by design: an update check must never
/// disturb attendance use (offline areas, GitHub rate limits, ...).
class UpdateService {
  UpdateService(this._store);

  final KeyValueStore _store;

  static const MethodChannel _channel = MethodChannel(
    'com.kir.staffattendance/updater',
  );

  static String _dismissedKey(String version) =>
      'trd.update.dismissed.v1.$version';

  Future<bool> isDismissed(String version) async {
    try {
      return await _store.getString(_dismissedKey(version)) == '1';
    } catch (_) {
      return false;
    }
  }

  Future<void> dismiss(String version) async {
    try {
      await _store.setString(_dismissedKey(version), '1');
    } catch (_) {
      // Losing the dismissal only means the card may show again next launch.
    }
  }

  /// Removes a previous dismissal (used by the manual "Check for updates"
  /// action so the card can show again on demand).
  Future<void> clearDismissal(String version) async {
    try {
      await _store.remove(_dismissedKey(version));
    } catch (_) {
      // Non-fatal: the manual check still reports the latest version.
    }
  }

  /// Fetches the latest published release info as-is (any version), or null
  /// when GitHub cannot be reached or the payload has no APK asset. Used by
  /// the manual "Check for updates" action, which needs to distinguish
  /// "already latest" from "check failed".
  Future<UpdateReleaseInfo?> fetchLatestRelease() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client
          .getUrl(Uri.parse(AppConstants.latestReleaseApiUrl))
          .timeout(const Duration(seconds: 15));
      request.followRedirects = true;
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'TRD-Attendance/${AppConstants.appVersion}',
      );
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/vnd.github+json',
      );
      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      if (response.statusCode != 200) {
        await response.drain<void>();
        return null;
      }
      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return UpdateReleaseInfo.fromGithubJson(decoded);
    } catch (error) {
      debugPrint('Update check failed: $error');
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Returns release info only when a newer APK release exists and the user
  /// has not dismissed that version. Any problem means "no update".
  Future<UpdateReleaseInfo?> checkForUpdate(String currentVersion) async {
    final info = await fetchLatestRelease();
    if (info == null) {
      return null;
    }
    if (!UpdateReleaseInfo.isNewerThan(info.version, currentVersion)) {
      return null;
    }
    if (await isDismissed(info.version)) {
      return null;
    }
    return info;
  }

  /// Downloads the APK into the app's external files directory (no storage
  /// permission needed on Android). [isCancelled] is polled per chunk; when
  /// it flips, the partial file is deleted and null is returned.
  Future<File?> downloadApk(
    UpdateReleaseInfo info, {
    required void Function(double? progress) onProgress,
    required bool Function() isCancelled,
  }) async {
    final directory = await _downloadDirectory();
    final file = File('${directory.path}/${info.apkFileName}');
    if (await file.exists()) {
      await file.delete();
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    IOSink? sink;
    try {
      final request = await client.getUrl(Uri.parse(info.apkUrl));
      request.followRedirects = true;
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'TRD-Attendance/${AppConstants.appVersion}',
      );
      final response = await request.close();
      if (response.statusCode != 200) {
        await response.drain<void>();
        throw Exception('Download failed (${response.statusCode})');
      }

      final totalFromHeader = response.contentLength;
      final total = totalFromHeader > 0
          ? totalFromHeader
          : (info.apkSizeBytes ?? 0);
      sink = file.openWrite();
      var received = 0;
      await for (final chunk in response) {
        if (isCancelled()) {
          await sink.close();
          if (await file.exists()) {
            await file.delete();
          }
          return null;
        }
        sink.add(chunk);
        received += chunk.length;
        onProgress(total > 0 ? received / total : null);
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (total > 0 && received != total) {
        if (await file.exists()) {
          await file.delete();
        }
        throw Exception('Download incomplete. Please try again.');
      }
      return file;
    } finally {
      await sink?.close();
      client.close(force: true);
    }
  }

  Future<Directory> _downloadDirectory() async {
    final base =
        await getExternalStorageDirectory() ??
        await getApplicationDocumentsDirectory();
    final directory = Directory('${base.path}/updates');
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  /// Opens the Android installer for a downloaded APK.
  ///
  /// Returns `installing` when the installer was opened,
  /// `needs_permission` when the user must first allow installs from this
  /// app in system settings, or `error:<message>`.
  Future<String> installApk(File file) async {
    try {
      final result = await _channel.invokeMethod<String>('installApk', {
        'path': file.absolute.path,
      });
      return result ?? 'error:unknown';
    } on PlatformException catch (error) {
      return 'error:${error.message ?? error.code}';
    } catch (error) {
      return 'error:$error';
    }
  }
}
