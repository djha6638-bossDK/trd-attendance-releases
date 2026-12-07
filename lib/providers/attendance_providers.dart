import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/attendance_record.dart';
import '../data/models/attendance_request.dart';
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

/// The signed-in staff member's own attendance requests, newest first.
/// Powers the staff bell and the request history screen.
final myAttendanceRequestsProvider = StreamProvider.autoDispose
    .family<List<AttendanceRequest>, String>((ref, uid) {
      return ref.watch(attendanceRequestRepositoryProvider).watchMine(uid);
    });

/// All pending attendance requests for the admin inbox, oldest first.
final pendingAttendanceRequestsProvider =
    StreamProvider.autoDispose<List<AttendanceRequest>>((ref) {
      return ref.watch(attendanceRequestRepositoryProvider).watchPending();
    });

/// Decided (approved or rejected) requests this staff member has not
/// seen yet (drives the red bell on the staff home).
final unseenRequestDecisionsProvider = FutureProvider.autoDispose
    .family<int, String>((ref, uid) async {
      final requests = await ref.watch(
        myAttendanceRequestsProvider(uid).future,
      );
      final seen = await ref
          .read(attendanceRequestRepositoryProvider)
          .seenRequestIds(uid);
      return requests
          .where(
            (request) =>
                request.state != AttendanceRequestState.pending &&
                !seen.contains(request.id),
          )
          .length;
    });
