import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/app/theme.dart';
import 'package:staff_attendance/data/models/staff_directory_entry.dart';
import 'package:staff_attendance/data/repositories/staff_directory_repository.dart';
import 'package:staff_attendance/providers/firebase_providers.dart';
import 'package:staff_attendance/screens/auth/register_screen.dart';

void main() {
  testWidgets('register screen validates fields and password confirmation', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(theme: AppTheme.light, home: const RegisterScreen()),
      ),
    );

    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('Employee ID'), findsOneWidget);
    expect(find.text('Full name'), findsOneWidget);
    expect(find.text('Designation'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Confirm password'), findsOneWidget);

    await tester.ensureVisible(find.text('Create account'));
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(find.text('Enter your employee ID'), findsOneWidget);
    expect(find.text('Enter your full name'), findsOneWidget);
    expect(find.text('Enter your designation'), findsOneWidget);
    expect(find.text('Create a password'), findsOneWidget);
    expect(find.text('Re-enter your password'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'KIR900');
    await tester.enterText(fields.at(1), 'Test User');
    await tester.enterText(fields.at(2), 'Technician');
    await tester.enterText(fields.at(3), 'secret1');
    await tester.enterText(fields.at(4), 'secret2');

    // Let the employee-number directory lookup (600 ms debounce) finish.
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Create account'));
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(find.text('Passwords do not match'), findsOneWidget);
  });

  testWidgets('directory match prefills name and designation', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          staffDirectoryGatewayProvider.overrideWithValue(_FakeDirectory()),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const RegisterScreen()),
      ),
    );

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'KIR777');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();

    final updated = tester
        .widgetList<TextFormField>(find.byType(TextFormField))
        .toList();
    expect(updated[1].controller!.text, 'Test Person');
    expect(updated[2].controller!.text, 'Technician');
    expect(find.textContaining('Staff record found'), findsOneWidget);
  });
}

class _FakeDirectory implements StaffDirectoryGateway {
  @override
  Future<StaffDirectoryEntry?> fetchByEmpId(String empId) async {
    if (empId == 'KIR777') {
      return const StaffDirectoryEntry(
        empId: 'KIR777',
        name: 'Test Person',
        designation: 'Technician',
        workingUnder: 'SSE/IC/TRD/KIR',
        gradePayLevel: '5',
        role: 'staff',
      );
    }
    return null;
  }
}
