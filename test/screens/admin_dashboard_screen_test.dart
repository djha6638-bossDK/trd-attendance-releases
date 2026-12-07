import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:staff_attendance/app/theme.dart';
import 'package:staff_attendance/core/date_utils.dart';
import 'package:staff_attendance/data/models/attendance_record.dart';
import 'package:staff_attendance/data/models/staff.dart';
import 'package:staff_attendance/data/models/staff_today_status.dart';
import 'package:staff_attendance/providers/admin_providers.dart';
import 'package:staff_attendance/providers/update_providers.dart';
import 'package:staff_attendance/services/update_service.dart';
import 'package:staff_attendance/screens/admin/admin_dashboard_screen.dart';

void main() {
  Staff staffUser(String uid, String name, String empId, String designation) {
    return Staff(
      uid: uid,
      empId: empId,
      name: name,
      designation: designation,
      phone: '',
      role: 'staff',
      active: true,
      mustChangePassword: false,
    );
  }

  AttendanceRecord recordFor(
    Staff who,
    AttendanceStatus status, {
    String? station,
  }) {
    final dateKey = AppDate.key(AppDate.todayIst());
    return AttendanceRecord(
      id: '${dateKey}_${who.uid}',
      uid: who.uid,
      phone: who.phone,
      empId: who.empId,
      staffName: who.name,
      date: dateKey,
      status: status,
      station: station,
      remark: null,
      markedAt: DateTime.utc(2026, 12, 7, 4, 0),
      updatedAt: DateTime.utc(2026, 12, 7, 4, 0),
      source: 'self',
    );
  }

  const admin = Staff(
    uid: 'admin-1',
    empId: '123',
    name: 'Admin One',
    designation: 'Officer',
    phone: '',
    role: 'admin',
    active: true,
    mustChangePassword: false,
  );

  final rahul = staffUser('u1', 'Rahul Kumar', 'KIR001', 'Technician');
  final priya = staffUser('u2', 'Priya Singh', 'KIR002', 'Clerk');
  final amit = staffUser('u3', 'Amit Verma', 'KIR003', 'Khalasi');
  final hiddenUser = Staff(
    uid: 'u9',
    empId: 'KIR099',
    name: 'Hidden User',
    designation: 'Technician',
    phone: '',
    role: 'staff',
    active: true,
    mustChangePassword: false,
    hiddenByAdmin: true,
  );

  final rahulRecord = recordFor(
    staffUser('u1', 'Rahul Kumar', 'KIR001', 'Technician'),
    AttendanceStatus.onDuty,
    station: 'Main gate',
  );

  AdminDashboardData dashboardData() => AdminDashboardData(
    visible: [
      StaffTodayStatus(
        staff: staffUser('u1', 'Rahul Kumar', 'KIR001', 'Technician'),
        today: rahulRecord,
      ),
      StaffTodayStatus(
        staff: staffUser('u2', 'Priya Singh', 'KIR002', 'Clerk'),
        today: recordFor(
          staffUser('u2', 'Priya Singh', 'KIR002', 'Clerk'),
          AttendanceStatus.leave,
        ),
      ),
      StaffTodayStatus(
        staff: staffUser('u3', 'Amit Verma', 'KIR003', 'Khalasi'),
        today: null,
      ),
    ],
    hidden: [hiddenUser],
  );

  Future<void> pumpDashboard(
    WidgetTester tester, {
    UpdateReleaseInfo? update,
    List<AttendanceRecord>? monthRecords,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminDashboardProvider.overrideWith(
            (ref, uid) async => dashboardData(),
          ),
          adminStaffMonthProvider.overrideWith(
            (ref, request) async => monthRecords ?? [rahulRecord],
          ),
          updateCheckProvider.overrideWith((ref) async => update),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const AdminDashboardScreen(staff: admin),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows every staff member with today status', (tester) async {
    await pumpDashboard(tester);

    expect(find.text('Admin One'), findsOneWidget);
    expect(find.text('ADMIN'), findsOneWidget);
    expect(find.text('Rahul Kumar'), findsOneWidget);
    expect(find.text('Main gate'), findsOneWidget);
    expect(find.text('Technician'), findsOneWidget);
    expect(find.text('Emp no. KIR001'), findsOneWidget);
    expect(find.text('Priya Singh'), findsOneWidget);
    expect(find.text('Amit Verma'), findsOneWidget);
    expect(find.text('On duty 1'), findsOneWidget);
    expect(find.text('Leave'), findsOneWidget);
    expect(find.text('Not marked'), findsWidgets);
    expect(find.textContaining('On duty 1'), findsOneWidget);
    // Hidden staff stay out of the main list.
    expect(find.text('Hidden User'), findsNothing);
  });

  testWidgets('search filters the staff list', (tester) async {
    await pumpDashboard(tester);

    await tester.enterText(find.byType(TextField), 'priya');
    await tester.pumpAndSettle();

    expect(find.text('Priya Singh'), findsOneWidget);
    expect(find.text('Rahul Kumar'), findsNothing);
  });

  testWidgets('staff detail shows location and hide action', (tester) async {
    await pumpDashboard(tester);

    await tester.tap(find.text('Rahul Kumar'));
    await tester.pumpAndSettle();

    expect(find.text('Duty location'), findsOneWidget);
    expect(find.text('Main gate'), findsWidgets);
    expect(find.textContaining('On duty 1'), findsWidgets);
    expect(find.text('Hide staff'), findsOneWidget);
  });

  testWidgets('hide asks for confirmation first', (tester) async {
    await pumpDashboard(tester);

    await tester.tap(find.text('Rahul Kumar'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Hide staff'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide staff'));
    await tester.pumpAndSettle();

    expect(find.text('Hide staff member?'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('shows update card when a newer release exists', (tester) async {
    await pumpDashboard(
      tester,
      update: const UpdateReleaseInfo(
        version: '9.9.9',
        tag: 'v9.9.9',
        apkUrl: 'https://example.com/TRD-Attendance-v9.9.9.apk',
        apkFileName: 'TRD-Attendance-v9.9.9.apk',
      ),
    );

    expect(find.text('New update available'), findsOneWidget);
    expect(find.text('Update now'), findsOneWidget);
  });

  testWidgets('drawer offers a manual update check', (tester) async {
    await pumpDashboard(tester);

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();

    expect(find.text('Check for updates'), findsOneWidget);
    expect(find.text('Hidden staff'), findsOneWidget);
  });

  testWidgets('leave detail shows the leave date range', (tester) async {
    final today = AppDate.todayIst();
    AttendanceRecord leaveOn(DateTime date) => AttendanceRecord(
      id: '${AppDate.key(date)}_u2',
      uid: 'u2',
      phone: '',
      empId: 'KIR002',
      staffName: 'Priya Singh',
      date: AppDate.key(date),
      status: AttendanceStatus.leave,
      station: null,
      remark: null,
      markedAt: DateTime.utc(2026, 12, 5, 4),
      updatedAt: DateTime.utc(2026, 12, 5, 4),
      source: 'self',
    );

    final from = DateTime(today.year, today.month, today.day - 2);
    await pumpDashboard(
      tester,
      monthRecords: [
        leaveOn(from),
        leaveOn(DateTime(today.year, today.month, today.day - 1)),
        leaveOn(today),
      ],
    );

    await tester.tap(find.text('Priya Singh'));
    await tester.pumpAndSettle();

    expect(find.text('Leave dates'), findsOneWidget);
    final dayMonth = DateFormat('d MMM');
    expect(
      find.text(
        '${dayMonth.format(from)} to ${dayMonth.format(today)} ${today.year}',
      ),
      findsOneWidget,
    );
  });

  testWidgets('filter menu narrows the staff list by status', (tester) async {
    await pumpDashboard(tester);

    await tester.tap(find.byIcon(Icons.filter_list_rounded));
    await tester.pumpAndSettle();
    expect(find.text('All staff'), findsOneWidget);
    expect(find.text('Rest staff'), findsOneWidget);

    await tester.tap(find.text('Leave staff'));
    await tester.pumpAndSettle();

    expect(find.text('Priya Singh'), findsOneWidget);
    expect(find.text('Rahul Kumar'), findsNothing);
    expect(find.text('Amit Verma'), findsNothing);
  });

  // Keep references used by fixtures readable for future tests.
  test('fixtures are distinct', () {
    expect(rahul.uid, 'u1');
    expect(priya.uid, 'u2');
    expect(amit.uid, 'u3');
  });
}
