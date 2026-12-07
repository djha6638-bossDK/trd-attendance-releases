import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/app/theme.dart';
import 'package:staff_attendance/data/models/staff.dart';
import 'package:staff_attendance/screens/settings/reminder_settings_screen.dart';

void main() {
  testWidgets('shows both reminder slots with default times', (tester) async {
    const staff = Staff(
      uid: 'uid-1',
      empId: 'KIR001',
      name: 'Rahul Kumar',
      designation: 'Technician',
      phone: '',
      role: 'staff',
      active: true,
      mustChangePassword: false,
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: const ReminderSettingsScreen(staff: staff),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Attendance reminder'), findsOneWidget);
    expect(find.text('Reminder 1'), findsOneWidget);
    expect(find.text('Reminder 2'), findsOneWidget);
    expect(find.text('09:30 AM'), findsOneWidget);
    expect(find.text('11:30 AM'), findsOneWidget);
    expect(find.byType(Switch), findsNWidgets(2));
  });
}
