/// Versioned keys for locally cached data.
///
/// A cache key always includes the staff uid, so signing out and signing in
/// with another account never shows the previous user's data.
class CacheKeys {
  CacheKeys._();

  /// Bump this when the stored JSON shape changes. Old entries are ignored and
  /// pruned automatically.
  static const String namespace = 'trd.cache.v1';

  /// All keys created by any cache version. Used while pruning.
  static const String legacyNamespace = 'trd.cache.';

  static String staff(String uid) => '$namespace.staff.$uid';

  /// Cached full staff list for the admin dashboard, keyed by the admin's
  /// uid. The prune pass only understands today/month keys and leaves this
  /// (and other) key types untouched.
  static String staffList(String uid) => '$namespace.staffall.$uid';

  /// Cached global app settings (admin attendance deadline).
  static const String appSettings = '$namespace.settings.app';

  /// Request ids a staff member has already seen (for the bell badge).
  static String seenRequests(String uid) => '$namespace.reqseen.$uid';

  static String today(String uid, String dateKey) =>
      '$namespace.today.$uid.$dateKey';

  static String month(String uid, String monthKey) =>
      '$namespace.month.$uid.$monthKey';

  /// Returns the `yyyy-MM-dd` part of a cached day key, or null for another
  /// key type.
  static String? dateKeyFrom(String key, String uid) {
    final prefix = '$namespace.today.$uid.';
    if (!key.startsWith(prefix)) {
      return null;
    }
    return key.substring(prefix.length);
  }

  static bool isAttendanceKeyFor(String key, String uid) =>
      key.startsWith('$namespace.today.$uid.') ||
      key.startsWith('$namespace.month.$uid.');

  static bool isMonthKeyFor(String key, String uid) =>
      key.startsWith('$namespace.month.$uid.');
}
