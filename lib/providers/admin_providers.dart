import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/date_utils.dart';
import '../data/models/attendance_record.dart';
import '../data/models/staff.dart';
import '../data/models/staff_today_status.dart';
import 'attendance_providers.dart' show MonthRequest;
import 'firebase_providers.dart';

/// Joined dashboard data: visible staff with today's record, plus the
/// admin-hidden staff (shown only on the Hidden staff screen).
class AdminDashboardData {
  const AdminDashboardData({required this.visible, required this.hidden});

  final List<StaffTodayStatus> visible;
  final List<Staff> hidden;
}

/// Full staff list (fresh from Firestore, cache as offline fallback) so
/// new signups appear on the dashboard immediately. Admin-only data: the
/// rules reject this query for normal users.
final adminStaffListProvider = FutureProvider.autoDispose
    .family<List<Staff>, String>((ref, adminUid) {
      return ref
          .watch(staffRepositoryProvider)
          .getAllStaffFreshOrCache(adminUid);
    });

/// All attendance records for one date key. Fresh server read each time the
/// dashboard provider (re)loads; invalidated on pull-to-refresh.
final adminTodayAttendanceProvider = FutureProvider.autoDispose
    .family<List<AttendanceRecord>, String>((ref, dateKey) {
      return ref
          .watch(attendanceRepositoryProvider)
          .fetchAttendanceForDate(dateKey);
    });

/// One staff member's records for a month (admin detail sheet counts).
final adminStaffMonthProvider = FutureProvider.autoDispose
    .family<List<AttendanceRecord>, MonthRequest>((ref, request) {
      return ref
          .watch(attendanceRepositoryProvider)
          .fetchAttendanceForUserMonth(request.uid, request.month);
    });

/// Staff list joined with today's attendance for the admin dashboard.
/// Admins themselves are excluded (they do not mark attendance).
final adminDashboardProvider = FutureProvider.autoDispose
    .family<AdminDashboardData, String>((ref, adminUid) async {
      final staffList = await ref.watch(
        adminStaffListProvider(adminUid).future,
      );
      final records = await ref.watch(
        adminTodayAttendanceProvider(AppDate.todayKey()).future,
      );
      final byUid = {for (final record in records) record.uid: record};

      final visible = <StaffTodayStatus>[];
      final hidden = <Staff>[];
      for (final staff in staffList) {
        if (staff.isAdmin) {
          continue;
        }
        if (staff.hiddenByAdmin) {
          hidden.add(staff);
        } else {
          visible.add(StaffTodayStatus(staff: staff, today: byUid[staff.uid]));
        }
      }
      return AdminDashboardData(visible: visible, hidden: hidden);
    });
