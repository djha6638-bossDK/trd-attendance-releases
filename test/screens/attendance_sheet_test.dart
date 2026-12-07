import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/app/theme.dart';
import 'package:staff_attendance/data/models/attendance_record.dart';
import 'package:staff_attendance/data/models/staff.dart';
import 'package:staff_attendance/data/models/app_settings.dart';
import 'package:staff_attendance/providers/attendance_providers.dart';
import 'package:staff_attendance/providers/auth_providers.dart';
import 'package:staff_attendance/providers/settings_providers.dart';
import 'package:staff_attendance/screens/attendance/attendance_sheet_screen.dart';

void main() {
  testWidgets('station field appears only for on duty', (tester) async {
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

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentStaffProvider.overrideWith((ref) async => staff),
          todayAttendanceOnceProvider.overrideWith(
            (ref, uid) => Future<AttendanceRecord?>.value(null),
          ),
          appSettingsProvider.overrideWith((ref) async => AppSettings.defaults),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const AttendanceSheetScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('On duty'), findsOneWidget);
    expect(find.text('Rest'), findsOneWidget);
    expect(find.text('Leave'), findsOneWidget);
    expect(find.text('Working station'), findsOneWidget);

    await tester.tap(find.text('Rest'));
    await tester.pumpAndSettle();
    expect(find.text('Working station'), findsNothing);
    expect(find.text('Leave from'), findsNothing);

    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.text('Working station'), findsNothing);
    expect(find.text('Leave from'), findsOneWidget);
    expect(find.text('Leave to'), findsOneWidget);

    await tester.tap(find.text('On duty'));
    await tester.pumpAndSettle();
    expect(find.text('Working station'), findsOneWidget);
    expect(find.text('Leave from'), findsNothing);
  });

  testWidgets('request mode shows reason field and send button', (
    tester,
  ) async {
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

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentStaffProvider.overrideWith((ref) async => staff),
          todayAttendanceOnceProvider.overrideWith(
            (ref, uid) => Future<AttendanceRecord?>.value(null),
          ),
          appSettingsProvider.overrideWith((ref) async => AppSettings.defaults),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const AttendanceSheetScreen(requestMode: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Request for attendance'), findsOneWidget);
    expect(find.text('Reason'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Send request'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Send request'), findsWidgets);
  });
}
