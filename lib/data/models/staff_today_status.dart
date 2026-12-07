import 'attendance_record.dart';
import 'staff.dart';

/// One staff member joined with today's attendance record (null when they
/// have not marked today yet). Built by the admin dashboard provider.
class StaffTodayStatus {
  const StaffTodayStatus({required this.staff, required this.today});

  final Staff staff;
  final AttendanceRecord? today;

  bool get isMarked => today != null;
  bool get isOnDuty => today?.isOnDuty ?? false;
  bool get isRest => today?.isRest ?? false;
  bool get isLeave => today?.isLeave ?? false;

  /// Duty location when marked On duty with a station, otherwise null.
  String? get station {
    final record = today;
    if (record == null || !record.isOnDuty) {
      return null;
    }
    return record.hasStation ? record.station : null;
  }
}
