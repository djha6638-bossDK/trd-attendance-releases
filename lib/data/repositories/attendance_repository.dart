import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../core/date_utils.dart';
import '../../core/firestore_paths.dart';
import '../cache/cache_keys.dart';
import '../cache/cache_policy.dart';
import '../cache/local_cache.dart';
import '../models/app_settings.dart';
import '../models/attendance_record.dart';
import '../models/staff.dart';

/// Thrown when today's attendance would be saved after the admin-set
/// filling deadline. The UI turns this into a prompt to send a request
/// for admin approval instead.
class AttendanceCutoffException implements Exception {
  const AttendanceCutoffException();

  @override
  String toString() => 'Attendance filling time has ended for today.';
}

class AttendanceRepository {
  AttendanceRepository(this._db, this._cache, {this.settingsLoader});

  final FirebaseFirestore _db;
  final LocalCache _cache;
  final Future<AppSettings> Function()? settingsLoader;

  /// Throws [AttendanceCutoffException] when the admin deadline is on and
  /// has passed. No-op without a settings loader (tests/other callers).
  Future<void> _throwIfPastCutoff() async {
    final loader = settingsLoader;
    if (loader == null) {
      return;
    }
    final settings = await loader();
    if (settings.isPastCutoff(AppDate.nowIst())) {
      throw const AttendanceCutoffException();
    }
  }

  /// Save is local-first. If Firestore has not acknowledged the write within
  /// this window, the entry is kept locally as pending and the UI can move on.
  static const Duration _writeTimeout = Duration(seconds: 4);

  CollectionReference<Map<String, dynamic>> get _attendance =>
      _db.collection(FirestorePaths.attendance);

  // ---------------------------------------------------------------------------
  // Today
  // ---------------------------------------------------------------------------

  Future<CachedValue<AttendanceRecord?>?> readTodayCached(
    String uid, {
    String? dateKey,
  }) {
    final key = dateKey ?? AppDate.todayKey();
    return _cache.read<AttendanceRecord?>(
      CacheKeys.today(uid, key),
      _decodeRecord,
    );
  }

  /// Returns today's record from the cache when present, otherwise fetches it.
  ///
  /// Used by the launch gate so a normal app open never waits for Firestore.
  Future<AttendanceRecord?> getToday(String uid) async {
    final cached = await readTodayCached(uid);
    if (cached != null) {
      return cached.value;
    }
    return fetchToday(uid);
  }

  /// Reads today's record from Firestore and updates the local cache.
  ///
  /// A pending local save is never overwritten by a server refresh.
  Future<AttendanceRecord?> fetchToday(String uid) {
    return _fetchToday(uid, AppDate.todayKey());
  }

  Future<AttendanceRecord?> _fetchToday(String uid, String dateKey) async {
    final cached = await readTodayCached(uid, dateKey: dateKey);
    if (cached?.pending == true) {
      return cached!.value;
    }

    final doc = await _attendance
        .doc(FirestorePaths.attendanceId(dateKey, uid))
        .get(const GetOptions(source: Source.server));
    final record = doc.exists ? AttendanceRecord.fromDoc(doc) : null;
    await _cache.write<AttendanceRecord?>(
      CacheKeys.today(uid, dateKey),
      record,
      encode: (value) => value?.toJson(),
    );
    return record;
  }

  /// Cache-first stream: cached data is emitted immediately, then a background
  /// refresh only happens when the entry is stale or missing.
  Stream<AttendanceRecord?> watchToday(String uid) async* {
    final dateKey = AppDate.todayKey();
    final cached = await readTodayCached(uid, dateKey: dateKey);

    if (cached != null) {
      yield cached.value;
      if (cached.pending || !cached.isStale(CachePolicy.todayAttendance)) {
        return;
      }
    }

    try {
      yield await _fetchToday(uid, dateKey);
    } catch (error) {
      debugPrint('Could not refresh today\'s attendance: $error');
      if (cached == null) {
        rethrow;
      }
    }
  }

  Future<bool> refreshTodayIfStale(String uid) async {
    final cached = await readTodayCached(uid);
    if (cached != null) {
      if (cached.pending || !cached.isStale(CachePolicy.todayAttendance)) {
        return false;
      }
    }
    await fetchToday(uid);
    return true;
  }

  // ---------------------------------------------------------------------------
  // Month
  // ---------------------------------------------------------------------------

  Future<CachedValue<List<AttendanceRecord>>?> readMonthCached(
    String uid,
    DateTime month,
  ) async {
    final cached = await _cache.read<List<AttendanceRecord>>(
      CacheKeys.month(uid, AppDate.monthKey(month)),
      _decodeMonth,
    );
    if (cached == null) {
      return null;
    }

    final merged = await _mergePendingForMonth(uid, month, cached.value);
    if (identical(merged, cached.value)) {
      return cached;
    }
    return CachedValue<List<AttendanceRecord>>(
      value: merged,
      savedAt: cached.savedAt,
      pending: cached.pending,
    );
  }

  /// Cache-first month stream. Past months are permanent; the current month is
  /// refreshed when its TTL expires.
  Stream<List<AttendanceRecord>> watchMonth(String uid, DateTime month) async* {
    final isCurrentMonth = AppDate.isSameMonth(month, AppDate.todayIst());
    final cached = await readMonthCached(uid, month);

    if (cached != null) {
      yield cached.value;
      if (!isCurrentMonth ||
          cached.pending ||
          !cached.isStale(CachePolicy.currentMonth)) {
        return;
      }
    }

    try {
      yield await fetchMonth(uid, month);
    } catch (error) {
      debugPrint('Could not refresh month attendance: $error');
      if (cached == null) {
        rethrow;
      }
    }
  }

  /// Reads the month from Firestore with a single one-time query (no listener).
  Future<List<AttendanceRecord>> fetchMonth(String uid, DateTime month) async {
    final start = AppDate.key(AppDate.monthStart(month));
    final end = AppDate.key(AppDate.nextMonthStart(month));

    final snapshot = await _attendance
        .where('uid', isEqualTo: uid)
        .where('date', isGreaterThanOrEqualTo: start)
        .where('date', isLessThan: end)
        .orderBy('date')
        .get(const GetOptions(source: Source.server));

    var records = snapshot.docs.map(AttendanceRecord.fromDoc).toList();
    final pending = await _pendingRecordsForMonth(uid, month);
    final hasPending = pending.isNotEmpty;

    if (hasPending) {
      final pendingDates = pending.map((record) => record.date).toSet();
      records = [
        ...records.where((record) => !pendingDates.contains(record.date)),
        ...pending,
      ]..sort((a, b) => a.date.compareTo(b.date));
    }

    await _cache.write<List<AttendanceRecord>>(
      CacheKeys.month(uid, AppDate.monthKey(month)),
      records,
      encode: (items) => items.map((record) => record.toJson()).toList(),
      pending: hasPending,
    );
    return records;
  }

  // ---------------------------------------------------------------------------
  // Admin dashboard reads (fresh server queries, no caching)
  // ---------------------------------------------------------------------------

  /// Every attendance record for one date, for the admin dashboard.
  /// Admin-only: security rules reject this for normal users. Sorted by the
  /// caller (single-field equality needs no composite index).
  Future<List<AttendanceRecord>> fetchAttendanceForDate(String dateKey) async {
    final snapshot = await _attendance
        .where('date', isEqualTo: dateKey)
        .get(const GetOptions(source: Source.server));
    return snapshot.docs.map(AttendanceRecord.fromDoc).toList();
  }

  /// One staff member's attendance for a month, for the admin detail view.
  /// Admin-only: security rules reject this for normal users.
  Future<List<AttendanceRecord>> fetchAttendanceForUserMonth(
    String uid,
    DateTime month,
  ) async {
    final start = AppDate.key(AppDate.monthStart(month));
    final end = AppDate.key(AppDate.nextMonthStart(month));
    final snapshot = await _attendance
        .where('uid', isEqualTo: uid)
        .where('date', isGreaterThanOrEqualTo: start)
        .where('date', isLessThan: end)
        .orderBy('date')
        .get(const GetOptions(source: Source.server));
    return snapshot.docs.map(AttendanceRecord.fromDoc).toList();
  }

  Future<bool> refreshMonthIfStale(String uid, DateTime month) async {
    final cached = await readMonthCached(uid, month);
    final isCurrentMonth = AppDate.isSameMonth(month, AppDate.todayIst());
    if (cached != null) {
      if (!isCurrentMonth ||
          cached.pending ||
          !cached.isStale(CachePolicy.currentMonth)) {
        return false;
      }
    }
    await fetchMonth(uid, month);
    return true;
  }

  /// Seeds an empty current-month cache for a newly registered staff member.
  Future<void> seedEmptyMonth(String uid, DateTime month) {
    return _cache.write<List<AttendanceRecord>>(
      CacheKeys.month(uid, AppDate.monthKey(month)),
      const <AttendanceRecord>[],
      encode: (items) => items.map((record) => record.toJson()).toList(),
    );
  }

  // ---------------------------------------------------------------------------
  // Save (local-first)
  // ---------------------------------------------------------------------------

  /// Maximum number of days one leave application can cover.
  static const int maxLeaveDays = 31;

  Future<void> saveToday({
    required Staff staff,
    required AttendanceStatus status,
    required bool isNew,
    String? station,
    String? remark,
    bool bypassCutoff = false,
  }) async {
    if (!bypassCutoff) {
      await _throwIfPastCutoff();
    }
    return _saveForDate(
      staff: staff,
      day: AppDate.todayIst(),
      status: status,
      isNew: isNew,
      station: station,
      remark: remark,
    );
  }

  /// Marks every day from [from] to [to] (inclusive) as leave.
  ///
  /// Attendance is stored one document per day, so a leave range becomes one
  /// leave record per date. That keeps the month calendar and counts correct
  /// without any special range handling. Leave can only start today onwards
  /// (past dates are corrected by the office) and is capped at
  /// [maxLeaveDays] days per application.
  Future<void> saveLeaveRange({
    required Staff staff,
    required DateTime from,
    required DateTime to,
    bool bypassCutoff = false,
  }) async {
    final start = _dayOnly(from);
    final end = _dayOnly(to);

    if (start.isBefore(AppDate.todayIst())) {
      throw ArgumentError('Leave can start from today onwards.');
    }
    if (end.isBefore(start)) {
      throw ArgumentError('Leave end date must be on or after the start date.');
    }
    final days = _daysBetween(start, end) + 1;
    if (days > maxLeaveDays) {
      throw ArgumentError(
        'Leave can be applied for up to $maxLeaveDays days at a time.',
      );
    }
    if (!bypassCutoff) {
      final today = AppDate.todayIst();
      final touchesToday = !start.isAfter(today) && !end.isBefore(today);
      if (touchesToday) {
        await _throwIfPastCutoff();
      }
    }

    for (var offset = 0; offset < days; offset++) {
      await _saveForDate(
        staff: staff,
        day: DateTime(start.year, start.month, start.day + offset),
        status: AttendanceStatus.leave,
        isNew: true,
      );
    }
  }

  static DateTime _dayOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static int _daysBetween(DateTime from, DateTime to) => DateTime.utc(
    to.year,
    to.month,
    to.day,
  ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

  Future<void> _saveForDate({
    required Staff staff,
    required DateTime day,
    required AttendanceStatus status,
    required bool isNew,
    String? station,
    String? remark,
  }) async {
    final trimmedStation = station?.trim();
    if (status == AttendanceStatus.onDuty &&
        (trimmedStation == null || trimmedStation.isEmpty)) {
      throw ArgumentError('A working station is required when on duty.');
    }

    final now = DateTime.now().toUtc();
    final dateKey = AppDate.key(day);
    final month = AppDate.monthStart(day);
    final todayKey = CacheKeys.today(staff.uid, dateKey);
    final monthKey = CacheKeys.month(staff.uid, AppDate.monthKey(month));

    final previousToday = await readTodayCached(staff.uid, dateKey: dateKey);
    final previousMonth = await _cache.read<List<AttendanceRecord>>(
      monthKey,
      _decodeMonth,
    );

    final trimmedRemark = remark?.trim();
    final record = AttendanceRecord(
      id: FirestorePaths.attendanceId(dateKey, staff.uid),
      uid: staff.uid,
      phone: staff.phone,
      empId: staff.empId,
      staffName: staff.name,
      date: dateKey,
      status: status,
      station: status == AttendanceStatus.onDuty ? trimmedStation : null,
      remark: trimmedRemark == null || trimmedRemark.isEmpty
          ? null
          : trimmedRemark,
      markedAt: previousToday?.value?.markedAt ?? now,
      updatedAt: now,
      source: 'self',
    );

    // Show the save immediately, before Firestore answers.
    await _cache.write<AttendanceRecord?>(
      todayKey,
      record,
      encode: (value) => value?.toJson(),
      pending: true,
      savedAt: now,
    );
    await _upsertMonthCache(monthKey, previousMonth, record);

    // The cache can be ahead of the server, so derive create/update from the
    // local record instead of trusting only the form state.
    final creating = previousToday?.value == null && isNew;
    final write = _writeToFirestore(record, creating: creating);

    try {
      await write.timeout(_writeTimeout);
      await markPendingSyncedForDate(staff.uid, dateKey);
    } on TimeoutException {
      // Firestore keeps the write queued. Mark it synced when it completes.
      unawaited(
        write
            .then((_) => markPendingSyncedForDate(staff.uid, dateKey))
            .catchError((Object error) {
              debugPrint('Queued attendance save failed: $error');
            }),
      );
    } on FirebaseException catch (error) {
      if (_isRetryable(error)) {
        debugPrint('Attendance save queued for retry: $error');
        return;
      }
      await _restore(previousToday, previousMonth, todayKey, monthKey);
      rethrow;
    } catch (error) {
      await _restore(previousToday, previousMonth, todayKey, monthKey);
      rethrow;
    }
  }

  /// Resolves local saves that are still marked pending.
  ///
  /// Firestore normally flushes queued writes by itself. This method covers
  /// the case where the app was restarted, the SDK dropped the write, or the
  /// save happened just before midnight: it verifies each server document and
  /// re-sends the local record when needed.
  Future<void> reconcilePendingSaves(String uid) async {
    final allKeys = await _cache.pendingKeysFor(uid);
    final pendingDays = <String, CachedValue<AttendanceRecord?>>{};
    for (final key in allKeys) {
      final dateKey = CacheKeys.dateKeyFrom(key, uid);
      if (dateKey == null) {
        continue;
      }
      final cached = await _cache.read<AttendanceRecord?>(key, _decodeRecord);
      if (cached?.pending == true) {
        pendingDays[dateKey] = cached!;
      }
    }

    if (pendingDays.isEmpty) {
      // A month entry can be left pending if its day entry was already
      // pruned. Once Firestore has no queued writes left, clear that flag so
      // the month can refresh again.
      final pendingMonths = allKeys
          .where((key) => CacheKeys.isMonthKeyFor(key, uid))
          .toList();
      if (pendingMonths.isEmpty) {
        return;
      }
      try {
        await _db.waitForPendingWrites().timeout(const Duration(seconds: 5));
      } catch (error) {
        debugPrint('Attendance is still waiting to sync: $error');
        return;
      }
      for (final key in pendingMonths) {
        await _cache.markSynced(key);
      }
      return;
    }

    try {
      await _db.waitForPendingWrites().timeout(const Duration(seconds: 5));
    } catch (error) {
      debugPrint('Attendance is still waiting to sync: $error');
      return;
    }

    for (final entry in pendingDays.entries) {
      final dateKey = entry.key;
      final record = entry.value.value;
      if (record == null) {
        await markPendingSyncedForDate(uid, dateKey);
        continue;
      }

      try {
        final docRef = _attendance.doc(
          FirestorePaths.attendanceId(dateKey, uid),
        );
        final doc = await docRef.get(const GetOptions(source: Source.server));
        final remote = doc.exists ? AttendanceRecord.fromDoc(doc) : null;

        if (remote == null || !remote.hasSameContentAs(record)) {
          await _writeToFirestore(record, creating: !doc.exists);
        }
        await markPendingSyncedForDate(uid, dateKey);
      } catch (error) {
        debugPrint('Pending attendance for $dateKey could not sync: $error');
      }
    }
  }

  Future<void> markPendingSyncedForDate(String uid, String dateKey) async {
    await _cache.markSynced(CacheKeys.today(uid, dateKey));
    final date = DateTime.tryParse(dateKey);
    if (date != null) {
      await _cache.markSynced(CacheKeys.month(uid, AppDate.monthKey(date)));
    }
  }

  Future<void> _writeToFirestore(
    AttendanceRecord record, {
    required bool creating,
  }) {
    final data = <String, dynamic>{
      'uid': record.uid,
      'phone': record.phone,
      'empId': record.empId,
      'staffName': record.staffName,
      'date': record.date,
      'status': record.status.value,
      'station': record.status == AttendanceStatus.onDuty
          ? record.station
          : null,
      'remark': record.remark,
      'updatedAt': FieldValue.serverTimestamp(),
      'source': 'self',
    };

    if (creating) {
      data['markedAt'] = FieldValue.serverTimestamp();
      data['createdAt'] = FieldValue.serverTimestamp();
    }

    return _attendance.doc(record.id).set(data, SetOptions(merge: true));
  }

  Future<void> _upsertMonthCache(
    String monthKey,
    CachedValue<List<AttendanceRecord>>? previous,
    AttendanceRecord record,
  ) async {
    if (previous == null) {
      // A partial cache would incorrectly show the rest of the month as
      // unmarked. The home screen will fetch the full month on first use.
      return;
    }

    final records = [
      ...previous.value.where((item) => item.date != record.date),
      record,
    ]..sort((a, b) => a.date.compareTo(b.date));

    await _cache.write<List<AttendanceRecord>>(
      monthKey,
      records,
      encode: (items) => items.map((item) => item.toJson()).toList(),
      pending: true,
      // Keep the server-fetch time so a local save does not extend the month
      // TTL and hide office corrections for another week.
      savedAt: previous.savedAt,
    );
  }

  Future<void> _restore(
    CachedValue<AttendanceRecord?>? previousToday,
    CachedValue<List<AttendanceRecord>>? previousMonth,
    String todayKey,
    String monthKey,
  ) async {
    if (previousToday == null) {
      await _cache.remove(todayKey);
    } else {
      await _cache.write<AttendanceRecord?>(
        todayKey,
        previousToday.value,
        encode: (value) => value?.toJson(),
        pending: previousToday.pending,
        savedAt: previousToday.savedAt,
      );
    }

    if (previousMonth == null) {
      await _cache.remove(monthKey);
    } else {
      await _cache.write<List<AttendanceRecord>>(
        monthKey,
        previousMonth.value,
        encode: (items) => items.map((item) => item.toJson()).toList(),
        pending: previousMonth.pending,
        savedAt: previousMonth.savedAt,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /// Local records saved for [month] that Firestore has not acknowledged yet.
  ///
  /// This covers today's entry as well as future days of an offline leave
  /// application, which are cached under the same per-day keys.
  Future<List<AttendanceRecord>> _pendingRecordsForMonth(
    String uid,
    DateTime month,
  ) async {
    final keys = await _cache.pendingKeysFor(uid);
    final records = <AttendanceRecord>[];

    for (final key in keys) {
      final dateKey = CacheKeys.dateKeyFrom(key, uid);
      if (dateKey == null) {
        continue;
      }
      final date = DateTime.tryParse(dateKey);
      if (date == null || !AppDate.isSameMonth(date, month)) {
        continue;
      }
      final cached = await _cache.read<AttendanceRecord?>(key, _decodeRecord);
      if (cached?.pending == true && cached!.value != null) {
        records.add(cached.value!);
      }
    }

    records.sort((a, b) => a.date.compareTo(b.date));
    return records;
  }

  Future<List<AttendanceRecord>> _mergePendingForMonth(
    String uid,
    DateTime month,
    List<AttendanceRecord> records,
  ) async {
    final pending = await _pendingRecordsForMonth(uid, month);
    if (pending.isEmpty) {
      return records;
    }

    final pendingDates = pending.map((record) => record.date).toSet();
    return [
      ...records.where((record) => !pendingDates.contains(record.date)),
      ...pending,
    ]..sort((a, b) => a.date.compareTo(b.date));
  }

  static AttendanceRecord? _decodeRecord(Object? data) {
    if (data == null) {
      return null;
    }
    if (data is Map<String, dynamic>) {
      return AttendanceRecord.fromJson(data);
    }
    if (data is Map) {
      return AttendanceRecord.fromJson(Map<String, dynamic>.from(data));
    }
    throw const FormatException('Invalid cached attendance record');
  }

  static List<AttendanceRecord> _decodeMonth(Object? data) {
    if (data == null) {
      return const <AttendanceRecord>[];
    }
    if (data is! List) {
      throw const FormatException('Invalid cached attendance month');
    }
    return data
        .map((item) {
          if (item is Map<String, dynamic>) {
            return AttendanceRecord.fromJson(item);
          }
          if (item is Map) {
            return AttendanceRecord.fromJson(Map<String, dynamic>.from(item));
          }
          throw const FormatException('Invalid cached attendance record');
        })
        .toList(growable: false);
  }

  static bool _isRetryable(FirebaseException error) {
    return switch (error.code) {
      'unavailable' ||
      'deadline-exceeded' ||
      'aborted' ||
      'resource-exhausted' ||
      'internal' ||
      'unknown' => true,
      _ => false,
    };
  }
}
