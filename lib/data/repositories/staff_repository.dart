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

  // ---------------------------------------------------------------------------
  // Admin: full staff list and dashboard visibility
  // ---------------------------------------------------------------------------

  Future<CachedValue<List<Staff>>?> readAllStaffCached(String adminUid) {
    return _cache.read<List<Staff>>(
      CacheKeys.staffList(adminUid),
      _decodeStaffList,
    );
  }

  /// Cache-first full staff list (all roles, alphabetical). Kept for
  /// non-dashboard callers; the admin dashboard uses
  /// [getAllStaffFreshOrCache] so new signups appear immediately.
  Future<List<Staff>> getAllStaffCachedOrFetch(String adminUid) async {
    final cached = await readAllStaffCached(adminUid);
    if (cached != null && !cached.isStale(CachePolicy.staff)) {
      return cached.value;
    }
    return fetchAndCacheAllStaff(adminUid);
  }

  /// Fresh-first staff list for the admin dashboard.
  ///
  /// New signups must appear immediately, so the server is asked first and
  /// the cache is only an offline fallback. The dashboard re-runs this on
  /// every load and on pull-to-refresh (the list is small, so the extra
  /// read is negligible). [getAllStaffCachedOrFetch] keeps the older
  /// cache-first behaviour available for non-dashboard callers.
  Future<List<Staff>> getAllStaffFreshOrCache(String adminUid) async {
    try {
      return await fetchAndCacheAllStaff(adminUid);
    } catch (error) {
      final cached = await readAllStaffCached(adminUid);
      if (cached != null) {
        return cached.value;
      }
      rethrow;
    }
  }

  /// Reads every staff profile from Firestore and caches the list under the
  /// admin's uid. Admin-only: security rules reject this for normal users.
  Future<List<Staff>> fetchAndCacheAllStaff(String adminUid) async {
    final snapshot = await _staff
        .orderBy('name')
        .get(const GetOptions(source: Source.server));
    final staffList = snapshot.docs.map(Staff.fromDoc).toList();
    await _cache.write<List<Staff>>(
      CacheKeys.staffList(adminUid),
      staffList,
      encode: (items) => items.map((staff) => staff.toJson()).toList(),
    );
    return staffList;
  }

  /// Hides or unhides a staff member on the admin dashboard. This only
  /// changes visibility for admins; the account itself is untouched.
  /// Admin-only: security rules reject this for normal users.
  Future<void> setStaffHiddenByAdmin({
    required String adminUid,
    required String staffUid,
    required bool hidden,
  }) async {
    await _staff.doc(staffUid).update({'hiddenByAdmin': hidden});

    // Keep any cached copy of that staff profile honest, and force the
    // admin list to refetch next time (its TTL would otherwise keep
    // showing the stale list).
    final cached = await readCached(staffUid);
    final staff = cached?.value;
    if (staff != null) {
      await _cache.write<Staff>(
        CacheKeys.staff(staffUid),
        staff.copyWith(hiddenByAdmin: hidden),
        encode: (value) => value.toJson(),
        savedAt: cached!.savedAt,
      );
    }
    await _cache.remove(CacheKeys.staffList(adminUid));
  }

  static List<Staff> _decodeStaffList(Object? data) {
    if (data == null) {
      return const <Staff>[];
    }
    if (data is! List) {
      throw const FormatException('Invalid cached staff list');
    }
    return data
        .map((item) {
          if (item is Map<String, dynamic>) {
            return Staff.fromJson(item);
          }
          if (item is Map) {
            return Staff.fromJson(Map<String, dynamic>.from(item));
          }
          throw const FormatException('Invalid cached staff list');
        })
        .toList(growable: false);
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
