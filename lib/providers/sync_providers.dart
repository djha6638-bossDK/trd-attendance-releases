import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/date_utils.dart';
import '../data/models/attendance_record.dart';
import '../data/repositories/attendance_repository.dart';
import '../data/repositories/staff_repository.dart';
import '../providers/attendance_providers.dart';
import '../providers/auth_providers.dart';
import '../providers/firebase_providers.dart';

/// Coordinates cache refreshes at launch, on resume, at midnight and when the
/// user pulls to refresh.
class SyncController {
  SyncController(this._ref);

  final Ref _ref;

  AttendanceRepository get _attendance =>
      _ref.read(attendanceRepositoryProvider);

  StaffRepository get _staff => _ref.read(staffRepositoryProvider);

  /// Called when the app returns to the foreground.
  ///
  /// Only stale data is refreshed, so switching apps repeatedly does not cause
  /// extra Firestore reads. This also resolves local saves that were waiting
  /// for a connection.
  Future<void> onAppResume() async {
    try {
      await _runResumeSync();
    } catch (error) {
      // Cache maintenance must never crash app startup or resume.
      debugPrint('Resume sync failed: $error');
    }
  }

  Future<void> _runResumeSync() async {
    final user = _ref.read(authRepositoryProvider).currentUser;
    if (user == null) {
      return;
    }

    // On the very first launch there is no cache yet; splash/home load the
    // initial data themselves, so avoid duplicate reads.
    final cachedStaff = await _staff.readCached(user.uid);
    if (cachedStaff?.value == null) {
      return;
    }

    await _attendance.reconcilePendingSaves(user.uid);

    var staffRefreshed = false;
    try {
      staffRefreshed = await _staff.refreshIfStale(user.uid);
    } catch (error) {
      debugPrint('Staff resume refresh failed: $error');
    }

    try {
      await _attendance.refreshTodayIfStale(user.uid);
    } catch (error) {
      debugPrint('Today resume refresh failed: $error');
    }

    final month = AppDate.monthStart(AppDate.todayIst());
    try {
      await _attendance.refreshMonthIfStale(user.uid, month);
    } catch (error) {
      debugPrint('Month resume refresh failed: $error');
    }

    // Resuming the app can be the first sign of a new day (the splash screen
    // does not run again), including the weekly rest day. Mark it Rest when
    // needed so the calendar and today card stay correct without a cold
    // start. An existing entry is never overwritten.
    try {
      final staff = (await _staff.readCached(user.uid))?.value;
      if (staff != null && staff.isRestDay(AppDate.todayIst())) {
        final existing = await _attendance.getToday(user.uid);
        if (existing == null) {
          await _attendance.saveToday(
            staff: staff,
            status: AttendanceStatus.rest,
            isNew: true,
            bypassCutoff: true,
          );
        }
      }
    } catch (error) {
      debugPrint('Rest day auto-mark failed: $error');
    }

    if (staffRefreshed) {
      _ref.invalidate(currentStaffProvider);
    }
    _ref.invalidate(todayAttendanceProvider(user.uid));
    _ref.invalidate(monthAttendanceProvider((uid: user.uid, month: month)));
  }

  /// Forces fresh data for pull-to-refresh.
  ///
  /// Returns false when at least one request failed. Cached data stays visible
  /// either way.
  Future<bool> refreshAll(String uid, DateTime month) async {
    var staffRefreshed = false;
    var todayRefreshed = false;
    var monthRefreshed = false;

    try {
      await _staff.fetchAndCache(uid);
      staffRefreshed = true;
    } catch (error) {
      debugPrint('Staff refresh failed: $error');
    }

    try {
      await _attendance.fetchToday(uid);
      todayRefreshed = true;
    } catch (error) {
      debugPrint('Today refresh failed: $error');
    }

    try {
      await _attendance.fetchMonth(uid, month);
      monthRefreshed = true;
    } catch (error) {
      debugPrint('Month refresh failed: $error');
    }

    // Only invalidate what actually changed, so a failed refresh does not
    // immediately trigger the same request again through a provider rebuild.
    if (staffRefreshed) {
      _ref.invalidate(currentStaffProvider);
    }
    if (todayRefreshed) {
      _ref.invalidate(todayAttendanceProvider(uid));
    }
    if (monthRefreshed) {
      _ref.invalidate(monthAttendanceProvider((uid: uid, month: month)));
    }
    return staffRefreshed && todayRefreshed && monthRefreshed;
  }
}

final syncControllerProvider = Provider<SyncController>(
  (ref) => SyncController(ref),
);
