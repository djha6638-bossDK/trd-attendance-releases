import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/app/theme.dart';
import 'package:staff_attendance/data/models/app_settings.dart';
import 'package:staff_attendance/data/models/staff.dart';
import 'package:staff_attendance/providers/settings_providers.dart';
import 'package:staff_attendance/screens/admin/attendance_deadline_screen.dart';

void main() {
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

  testWidgets('shows the deadline switch, time row only when on', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appSettingsProvider.overrideWith((ref) async => AppSettings.defaults),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const AttendanceDeadlineScreen(admin: admin),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Attendance deadline'), findsOneWidget);
    expect(find.text('Deadline on'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsOneWidget);
    expect(find.text('Deadline time'), findsNothing);
  });
}
