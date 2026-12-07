import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/app/theme.dart';
import 'package:staff_attendance/data/models/staff.dart';
import 'package:staff_attendance/providers/admin_providers.dart';
import 'package:staff_attendance/screens/admin/hidden_staff_screen.dart';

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

  const hiddenUser = Staff(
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

  testWidgets('hidden staff shows name, details and unhide button', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminDashboardProvider.overrideWith(
            (ref, uid) async =>
                const AdminDashboardData(visible: [], hidden: [hiddenUser]),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const HiddenStaffScreen(admin: admin),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hidden User'), findsOneWidget);
    expect(find.textContaining('KIR099'), findsOneWidget);
    expect(find.text('Unhide'), findsOneWidget);
  });

  testWidgets('unhide asks for confirmation first', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminDashboardProvider.overrideWith(
            (ref, uid) async =>
                const AdminDashboardData(visible: [], hidden: [hiddenUser]),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const HiddenStaffScreen(admin: admin),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Unhide'));
    await tester.pumpAndSettle();

    expect(find.text('Unhide staff member?'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Cancelled: dialog gone, staff still listed.
    expect(find.text('Unhide staff member?'), findsNothing);
    expect(find.text('Hidden User'), findsOneWidget);
  });
}
