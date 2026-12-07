import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../core/firestore_paths.dart';
import '../cache/cache_keys.dart';
import '../cache/key_value_store.dart';
import '../models/app_settings.dart';

/// Reads/writes the single global settings document (`appSettings/main`).
///
/// Writes are admin-only (enforced by security rules). Reads are
/// cache-backed: the last known settings are kept locally so the filling
/// deadline is known offline and at splash time without waiting on the
/// network.
class AppSettingsRepository {
  AppSettingsRepository(this._db, this._store);

  final FirebaseFirestore _db;
  final KeyValueStore _store;

  DocumentReference<Map<String, dynamic>> get _doc => _db
      .collection(FirestorePaths.appSettings)
      .doc(FirestorePaths.mainSettingsDoc);

  /// Last known settings from the local cache, or defaults when nothing
  /// was ever fetched. Never throws.
  Future<AppSettings> readCachedSettings() async {
    try {
      final raw = await _store.getString(CacheKeys.appSettings);
      if (raw == null || raw.isEmpty) {
        return AppSettings.defaults;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return AppSettings.defaults;
      }
      return AppSettings.fromJson(decoded);
    } catch (_) {
      return AppSettings.defaults;
    }
  }

  Future<void> _cacheSettings(AppSettings settings) async {
    try {
      await _store.setString(
        CacheKeys.appSettings,
        jsonEncode(settings.toJson()),
      );
    } catch (_) {
      // Non-fatal: the next launch simply refetches.
    }
  }

  /// Fresh server read (also refreshes the local cache). Returns defaults
  /// when the document does not exist yet.
  Future<AppSettings> fetchSettings() async {
    final doc = await _doc.get(const GetOptions(source: Source.server));
    final settings = doc.exists
        ? AppSettings.fromDoc(doc)
        : AppSettings.defaults;
    await _cacheSettings(settings);
    return settings;
  }

  /// Server-first, cache as offline fallback. This is what the settings
  /// provider uses so deadline changes apply on the next app open.
  Future<AppSettings> getSettingsFreshOrCache() async {
    try {
      return await fetchSettings();
    } catch (error) {
      debugPrint('Could not fetch app settings, using cache: $error');
      return readCachedSettings();
    }
  }

  /// Admin-only (rules enforce). Persists and caches the new settings.
  Future<void> saveSettings(AppSettings settings) async {
    await _doc.set({
      ...settings.toJson(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await _cacheSettings(settings);
  }
}
