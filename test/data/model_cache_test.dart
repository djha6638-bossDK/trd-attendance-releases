import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/core/app_constants.dart';
import 'package:staff_attendance/data/models/attendance_record.dart';
import 'package:staff_attendance/data/models/staff.dart';

void main() {
  test('staff JSON round-trip keeps every field', () {
    const staff = Staff(
      uid: 'uid-1',
      empId: 'KIR001',
      name: 'Rahul Kumar',
      designation: 'Technician',
      phone: '+919000000001',
      role: 'staff',
      active: true,
      mustChangePassword: true,
    );

    final restored = Staff.fromJson(staff.toJson());

    expect(restored.uid, staff.uid);
    expect(restored.empId, staff.empId);
    expect(restored.name, staff.name);
    expect(restored.designation, staff.designation);
    expect(restored.phone, staff.phone);
    expect(restored.role, staff.role);
    expect(restored.active, staff.active);
    expect(restored.mustChangePassword, staff.mustChangePassword);
  });

  test('attendance JSON round-trip keeps timestamps and optional fields', () {
    final record = AttendanceRecord(
      id: '2026-12-06_uid-1',
      uid: 'uid-1',
      phone: '+919000000001',
      empId: 'KIR001',
      staffName: 'Rahul Kumar',
      date: '2026-12-06',
      status: AttendanceStatus.onDuty,
      station: 'Main gate',
      remark: 'Morning shift',
      markedAt: DateTime.utc(2026, 12, 6, 3, 45),
      updatedAt: DateTime.utc(2026, 12, 6, 4, 5),
      source: 'self',
    );

    final restored = AttendanceRecord.fromJson(record.toJson());

    expect(restored.id, record.id);
    expect(restored.uid, record.uid);
    expect(restored.date, record.date);
    expect(restored.status, AttendanceStatus.onDuty);
    expect(restored.station, 'Main gate');
    expect(restored.remark, 'Morning shift');
    expect(restored.markedAt, record.markedAt);
    expect(restored.updatedAt, record.updatedAt);
    expect(restored.source, 'self');
  });

  test('hasSameContentAs ignores server timestamps', () {
    final local = AttendanceRecord(
      id: '2026-12-06_uid-1',
      uid: 'uid-1',
      phone: '',
      empId: 'KIR001',
      staffName: 'Rahul Kumar',
      date: '2026-12-06',
      status: AttendanceStatus.rest,
      station: null,
      remark: null,
      markedAt: DateTime.utc(2026, 12, 6, 3),
      updatedAt: DateTime.utc(2026, 12, 6, 3),
      source: 'self',
    );
    final remote = AttendanceRecord(
      id: local.id,
      uid: local.uid,
      phone: '',
      empId: local.empId,
      staffName: local.staffName,
      date: local.date,
      status: local.status,
      station: null,
      remark: null,
      markedAt: DateTime.utc(2026, 12, 6, 4),
      updatedAt: DateTime.utc(2026, 12, 6, 4),
      source: 'self',
    );

    expect(local.hasSameContentAs(remote), isTrue);
  });

  test('legacy off_duty status reads as rest', () {
    expect(AttendanceStatus.fromValue('off_duty'), AttendanceStatus.rest);
    expect(AttendanceStatus.fromValue('leave')?.label, 'Leave');
    expect(AttendanceStatus.fromValue('rest')?.label, 'Rest');
  });

  test('staff rest day mapping and defaults', () {
    const sundayOff = Staff(
      uid: 'uid-1',
      empId: 'KIR001',
      name: 'Rahul Kumar',
      designation: 'Technician',
      phone: '+919000000001',
      role: 'staff',
      active: true,
      mustChangePassword: false,
      restDay: 'sunday',
    );

    // 2026-12-13 is a Sunday, 2026-12-07 is a Monday.
    expect(sundayOff.isRestDay(DateTime(2026, 12, 13)), isTrue);
    expect(sundayOff.isRestDay(DateTime(2026, 12, 7)), isFalse);
    expect(sundayOff.restDayLabel, 'Sunday');

    final notFixed = Staff.fromMap({'uid': 'uid-2'});
    expect(notFixed.restDay, 'not_fixed');
    expect(notFixed.isRestDay(DateTime(2026, 12, 13)), isFalse);
    expect(notFixed.restDayLabel, 'Not fixed');

    expect(Staff.labelForRestDay('monday'), 'Monday');
    expect(Staff.labelForRestDay('bogus'), 'Not fixed');
    expect(Staff.normalizeRestDay(null), 'not_fixed');
    expect(sundayOff.copyWith(restDay: 'bogus').restDay, 'not_fixed');
  });

  test('hiddenByAdmin parses, round-trips and defaults false', () {
    final staff = Staff.fromMap({'uid': 'uid-9', 'hiddenByAdmin': true});
    expect(staff.hiddenByAdmin, isTrue);
    expect(Staff.fromJson(staff.toJson()).hiddenByAdmin, isTrue);
    expect(staff.copyWith(hiddenByAdmin: false).hiddenByAdmin, isFalse);
    expect(Staff.fromMap({'uid': 'uid-10'}).hiddenByAdmin, isFalse);
  });

  test('allowlisted employee ids get admin access', () {
    expect(AppConstants.isAdminEmpId('123'), isTrue);
    expect(AppConstants.isAdminEmpId(' 123 '), isTrue);
    expect(AppConstants.isAdminEmpId('124'), isFalse);
    expect(AppConstants.isAdminEmpId('KIR001'), isFalse);
  });
}
