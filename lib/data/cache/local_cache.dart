import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'cache_keys.dart';
import 'key_value_store.dart';

/// A value read from the local cache, together with its age metadata.
class CachedValue<T> {
  const CachedValue({
    required this.value,
    required this.savedAt,
    required this.pending,
  });

  final T value;

  /// When this value was last written. For local-first saves this is the time
  /// of the local write, not the server acknowledgement.
  final DateTime savedAt;

  /// True when a local change has not been confirmed by the server yet.
  final bool pending;

  bool isStale(Duration ttl, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    return !reference.isBefore(savedAt.add(ttl));
  }
}

/// JSON snapshot cache backed by [KeyValueStore].
///
/// The envelope keeps the data, its save time and a pending flag together in
/// one SharedPreferences value, so a read can never observe a half-written
/// record.
class LocalCache {
  LocalCache(this._store);

  final KeyValueStore _store;

  static const int _schemaVersion = 1;

  Future<CachedValue<T>?> read<T>(
    String key,
    T Function(Object? data) decode,
  ) async {
    final raw = await _store.getString(key);
    if (raw == null) {
      return null;
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic> ||
          decoded['version'] != _schemaVersion) {
        return null;
      }

      final savedAt = DateTime.tryParse('${decoded['savedAt'] ?? ''}');
      if (savedAt == null) {
        return null;
      }

      return CachedValue<T>(
        value: decode(decoded['data']),
        savedAt: savedAt,
        pending: decoded['pending'] == true,
      );
    } catch (error) {
      debugPrint('Ignoring unreadable cache entry $key: $error');
      return null;
    }
  }

  Future<void> write<T>(
    String key,
    T value, {
    required Object? Function(T value) encode,
    bool pending = false,
    DateTime? savedAt,
  }) async {
    final envelope = <String, dynamic>{
      'version': _schemaVersion,
      'savedAt': (savedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'pending': pending,
      'data': encode(value),
    };
    await _store.setString(key, jsonEncode(envelope));
  }

  /// Marks a cache entry as confirmed by the server without changing its data
  /// or save time.
  Future<void> markSynced(String key) async {
    final raw = await _store.getString(key);
    if (raw == null) {
      return;
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic> ||
          decoded['version'] != _schemaVersion ||
          decoded['pending'] != true) {
        return;
      }
      decoded['pending'] = false;
      await _store.setString(key, jsonEncode(decoded));
    } catch (error) {
      debugPrint('Could not mark cache entry $key as synced: $error');
    }
  }

  Future<void> remove(String key) => _store.remove(key);

  Future<bool> isPending(String key) async {
    final raw = await _store.getString(key);
    if (raw == null) {
      return false;
    }
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> && decoded['pending'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Keys for the given user that contain a locally saved, unconfirmed change.
  Future<List<String>> pendingKeysFor(String uid) async {
    final allKeys = await _store.keys();
    final pending = <String>[];
    for (final key in allKeys) {
      if (!CacheKeys.isAttendanceKeyFor(key, uid)) {
        continue;
      }
      final raw = await _store.getString(key);
      if (raw == null) {
        continue;
      }
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic> && decoded['pending'] == true) {
          pending.add(key);
        }
      } catch (_) {
        // A corrupt entry is ignored; pruning will remove it later.
      }
    }
    return pending;
  }

  /// Removes old day/month keys and entries from older schema versions.
  ///
  /// Past months are useful for the calendar, so they are kept for a year.
  /// Day snapshots are only needed around the current date.
  Future<void> prune({DateTime? now}) async {
    final reference = now ?? DateTime.now();
    final oldestMonth = DateTime(reference.year, reference.month - 12);
    final oldestDay = DateTime(
      reference.year,
      reference.month,
      reference.day,
    ).subtract(const Duration(days: 14));

    final allKeys = await _store.keys();
    for (final key in allKeys) {
      if (!key.startsWith(CacheKeys.legacyNamespace)) {
        continue;
      }
      if (!key.startsWith(CacheKeys.namespace)) {
        await _store.remove(key);
        continue;
      }

      final parts = key.split('.');
      if (parts.length < 6) {
        continue;
      }
      final type = parts[3];
      final rawDate = parts.last;

      if (type == 'today') {
        final day = DateTime.tryParse(rawDate);
        if (day != null && day.isBefore(oldestDay) && !await isPending(key)) {
          await _store.remove(key);
        }
      } else if (type == 'month') {
        final month = DateTime.tryParse('$rawDate-01');
        if (month != null && month.isBefore(oldestMonth)) {
          await _store.remove(key);
        }
      }
    }
  }
}
