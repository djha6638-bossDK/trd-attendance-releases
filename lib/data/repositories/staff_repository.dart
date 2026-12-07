import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/firestore_paths.dart';
import '../cache/cache_keys.dart';
import '../cache/cache_policy.dart';
import '../cache/local_cache.dart';
import '../models/staff.dart';

class StaffRepository {
  StaffRepository(this._db, this._cache);

  final FirebaseFirestore _db;
  final LocalCache _cache;

  CollectionReference<Map<String, dynamic>> get _staff =>
      _db.collection(FirestorePaths.staff);

  Future<CachedValue<Staff?>?> readCached(String uid) {
    return _cache.read<Staff?>(CacheKeys.staff(uid), (data) {
      if (data == null) {
        return null;
      }
      if (data is Map<String, dynamic>) {
        return Staff.fromJson(data);
      }
      if (data is Map) {
        return Staff.fromJson(Map<String, dynamic>.from(data));
      }
      // A corrupt entry is treated as a cache miss, not as a missing profile.
      throw const FormatException('Invalid cached staff profile');
    });
  }

  /// Reads the profile from Firestore and updates the local cache.
  ///
  /// This is the only method that costs a Firestore read. A missing document
  /// removes the cache entry and returns null.
  Future<Staff?> fetchAndCache(String uid) async {
    final doc = await _staff
        .doc(uid)
        .get(const GetOptions(source: Source.server));
    if (!doc.exists) {
      await _cache.remove(CacheKeys.staff(uid));
      return null;
    }

    final staff = Staff.fromDoc(doc);
    await cacheStaff(staff);
    return staff;
  }

  /// Stores a profile fetched by another path (for example registration).
  Future<void> cacheStaff(Staff staff, {bool pending = false}) {
    return _cache.write<Staff>(
      CacheKeys.staff(staff.uid),
      staff,
      encode: (value) => value.toJson(),
      pending: pending,
    );
  }

  /// Returns cached data without touching the network, fetching only on a
  /// cache miss.
  Future<Staff?> getCachedOrFetch(String uid) async {
    final cached = await readCached(uid);
    if (cached != null) {
      return cached.value;
    }
    return fetchAndCache(uid);
  }

  /// Refreshes the profile only when the cache is missing or older than the
  /// staff TTL. Returns true when a network fetch was attempted.
  Future<bool> refreshIfStale(String uid) async {
    final cached = await readCached(uid);
    if (cached != null && !cached.isStale(CachePolicy.staff)) {
      return false;
    }
    await fetchAndCache(uid);
    return true;
  }

  /// Updates the weekly rest day (`monday`…`sunday` or `not_fixed`) in
  /// Firestore and in the cached profile.
  Future<void> updateRestDay(String uid, String restDay) async {
    final normalized = Staff.normalizeRestDay(restDay);
    await _staff.doc(uid).update({'restDay': normalized});

    final cached = await readCached(uid);
    final staff = cached?.value;
    if (staff == null) {
      return;
    }
    await _cache.write<Staff>(
      CacheKeys.staff(uid),
      staff.copyWith(restDay: normalized),
      encode: (value) => value.toJson(),
      savedAt: cached!.savedAt,
    );
  }

  Future<void> markPasswordChanged(String uid) async {
    await _staff.doc(uid).update({'mustChangePassword': false});

    final cached = await readCached(uid);
    final staff = cached?.value;
    if (staff == null) {
      return;
    }
    await _cache.write<Staff>(
      CacheKeys.staff(uid),
      staff.copyWith(mustChangePassword: false),
      encode: (value) => value.toJson(),
      savedAt: cached!.savedAt,
    );
  }
}
