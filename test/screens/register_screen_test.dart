import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/app/theme.dart';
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

    await tester.ensureVisible(find.text('Create account'));
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(find.text('Passwords do not match'), findsOneWidget);
  });
}
