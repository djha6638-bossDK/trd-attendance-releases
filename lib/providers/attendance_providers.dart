import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/attendance_record.dart';
import 'firebase_providers.dart';

/// Cache-first today's attendance. Cached data is emitted immediately; a
/// Firestore read only happens when the cache is missing or stale.
final todayAttendanceProvider = StreamProvider.autoDispose
    .family<AttendanceRecord?, String>(
      (ref, uid) => ref.watch(attendanceRepositoryProvider).watchToday(uid),
    );

/// One-time cache-first read of today's record, used to prefill the sheet.
final todayAttendanceOnceProvider = FutureProvider.autoDispose
    .family<AttendanceRecord?, String>(
      (ref, uid) => ref.watch(attendanceRepositoryProvider).getToday(uid),
    );

typedef MonthRequest = ({String uid, DateTime month});

/// Cache-first month data. Past months come from the cache; the current month
/// refreshes at most once per week.
final monthAttendanceProvider = StreamProvider.autoDispose
    .family<List<AttendanceRecord>, MonthRequest>(
      (ref, request) => ref
          .watch(attendanceRepositoryProvider)
          .watchMonth(request.uid, request.month),
    );
