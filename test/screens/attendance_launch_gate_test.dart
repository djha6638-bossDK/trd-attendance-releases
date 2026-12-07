import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:staff_attendance/app/theme.dart';
import 'package:staff_attendance/data/models/attendance_record.dart';
import 'package:staff_attendance/data/models/staff.dart';
import 'package:staff_attendance/providers/attendance_providers.dart';
import 'package:staff_attendance/providers/auth_providers.dart';
import 'package:staff_attendance/screens/attendance/attendance_sheet_screen.dart';

void main() {
  testWidgets('launch gate offers skip and opens home without saving', (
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

    final router = GoRouter(
      initialLocation: '/attendance',
      routes: [
        GoRoute(
          path: '/attendance',
          builder: (context, state) =>
              const AttendanceSheetScreen(launchGate: true),
        ),
        GoRoute(
          path: '/home',
          builder: (context, state) =>
              const Scaffold(body: Text('Home screen')),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentStaffProvider.overrideWith((ref) async => staff),
          todayAttendanceOnceProvider.overrideWith(
            (ref, uid) => Future<AttendanceRecord?>.value(null),
          ),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Skip for now'), findsOneWidget);
    expect(find.text('Save attendance'), findsOneWidget);

    await tester.tap(find.text('Skip for now'));
    await tester.pumpAndSettle();

    expect(find.text('Home screen'), findsOneWidget);
  });
}
