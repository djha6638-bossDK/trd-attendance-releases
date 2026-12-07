import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/app/theme.dart';
import 'package:staff_attendance/core/date_utils.dart';
import 'package:staff_attendance/data/models/attendance_record.dart';
import 'package:staff_attendance/data/models/attendance_request.dart';
import 'package:staff_attendance/data/models/staff.dart';
import 'package:staff_attendance/providers/attendance_providers.dart';
import 'package:staff_attendance/data/models/app_settings.dart';
import 'package:staff_attendance/providers/auth_providers.dart';
import 'package:staff_attendance/providers/settings_providers.dart';
import 'package:staff_attendance/providers/update_providers.dart';
import 'package:staff_attendance/screens/home/home_screen.dart';

void main() {
  const staff = Staff(
    uid: 'uid-1',
    empId: 'KIR001',
    name: 'Rahul Kumar',
    designation: 'Technician',
    phone: '+919000000001',
    role: 'staff',
    active: true,
    mustChangePassword: false,
  );

  AttendanceRecord recordFor(AttendanceStatus status) {
    final dateKey = AppDate.key(AppDate.todayIst());
    return AttendanceRecord(
      id: '${dateKey}_uid-1',
      uid: 'uid-1',
      phone: '+919000000001',
      empId: 'KIR001',
      staffName: 'Rahul Kumar',
      date: dateKey,
      status: status,
      station: status == AttendanceStatus.onDuty ? 'Main gate' : null,
      remark: null,
      markedAt: DateTime.utc(2026, 12, 5, 3, 45),
      updatedAt: DateTime.utc(2026, 12, 5, 3, 45),
      source: 'self',
    );
  }

  Future<void> pumpHome(
    WidgetTester tester,
    AttendanceRecord? today, {
    AppSettings settings = AppSettings.defaults,
    List<AttendanceRequest>? myRequests,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentStaffProvider.overrideWith((ref) async => staff),
          todayAttendanceProvider.overrideWith(
            (ref, uid) => Stream<AttendanceRecord?>.value(today),
          ),
          monthAttendanceProvider.overrideWith(
            (ref, request) => Stream.value(today == null ? const [] : [today]),
          ),
          updateCheckProvider.overrideWith((ref) async => null),
          appSettingsProvider.overrideWith((ref) async => settings),
          myAttendanceRequestsProvider.overrideWith(
            (ref, uid) => Stream.value(myRequests ?? const []),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('today card is hidden after on duty is marked', (tester) async {
    await pumpHome(tester, recordFor(AttendanceStatus.onDuty));

    expect(find.text('Today\'s attendance'), findsNothing);
    expect(find.text('Main gate'), findsNothing);
    expect(find.text('Update today\'s entry'), findsNothing);
    // The calendar still shows, including the legend.
    expect(find.text('This month'), findsOneWidget);
    expect(find.text('On duty 1'), findsWidgets);
  });

  testWidgets('today card stays visible on leave days', (tester) async {
    await pumpHome(tester, recordFor(AttendanceStatus.leave));

    expect(find.text('Today\'s attendance'), findsOneWidget);
    expect(find.text('Leave'), findsWidgets);
    expect(find.text('Update today\'s entry'), findsOneWidget);
  });

  testWidgets('today card prompts marking while unmarked', (tester) async {
    await pumpHome(tester, null);

    expect(find.text('Today\'s attendance'), findsOneWidget);
    expect(find.text('Mark attendance'), findsOneWidget);
  });

  testWidgets('info button opens app details with developer credit', (
    tester,
  ) async {
    await pumpHome(tester, null);

    expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.info_outline_rounded));
    await tester.pumpAndSettle();

    expect(find.text('DHIRAJ KR. JHA'), findsWidgets);
    expect(find.text('djha6638@gmail.com'), findsOneWidget);
  });

  testWidgets('unmarked card offers request after the deadline', (
    tester,
  ) async {
    final now = AppDate.nowIst();
    final oneMinuteAgo = (now.hour * 60 + now.minute + 1439) % 1440;
    await pumpHome(
      tester,
      null,
      settings: AppSettings(cutoffEnabled: true, cutoffMinutes: oneMinuteAgo),
    );

    expect(find.text('Request for attendance'), findsOneWidget);
    expect(find.text('Mark attendance'), findsNothing);
    expect(find.textContaining('Filling time ended'), findsOneWidget);
  });

  testWidgets('request option hides while a request is pending', (
    tester,
  ) async {
    final now = AppDate.nowIst();
    final oneMinuteAgo = (now.hour * 60 + now.minute + 1439) % 1440;
    final pending = AttendanceRequest(
      id: '${AppDate.todayKey()}_uid-1',
      uid: 'uid-1',
      empId: 'KIR001',
      staffName: 'Rahul Kumar',
      phone: '+919000000001',
      date: AppDate.todayKey(),
      status: AttendanceStatus.onDuty,
      station: 'Main gate',
      leaveFrom: null,
      leaveTo: null,
      reason: 'Bus late tha',
      state: AttendanceRequestState.pending,
      requestedAt: DateTime.utc(2026, 12, 7, 4),
    );
    await pumpHome(
      tester,
      null,
      settings: AppSettings(cutoffEnabled: true, cutoffMinutes: oneMinuteAgo),
      myRequests: [pending],
    );

    expect(find.text('Request for attendance'), findsNothing);
    expect(find.textContaining('waiting for admin approval'), findsOneWidget);
  });
}
