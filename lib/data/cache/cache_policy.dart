/// How long locally cached data stays fresh.
///
/// Fresh entries are shown without any Firestore read. Stale entries are shown
/// immediately and refreshed in the background; a manual pull-to-refresh
/// always forces a server read.
class CachePolicy {
  CachePolicy._();

  static const Duration staff = Duration(hours: 24);

  static const Duration todayAttendance = Duration(hours: 6);

  static const Duration currentMonth = Duration(days: 7);

  /// Past months never change for a staff member, so they are kept forever
  /// (until [LocalCache.prune] removes very old entries).
  static const Duration pastMonth = Duration.zero;
}
