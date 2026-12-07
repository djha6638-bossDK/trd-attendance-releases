import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/app/theme.dart';
import 'package:staff_attendance/data/models/attendance_record.dart';
import 'package:staff_attendance/data/models/attendance_request.dart';
import 'package:staff_attendance/data/models/staff.dart';
import 'package:staff_attendance/providers/attendance_providers.dart';
import 'package:staff_attendance/screens/admin/attendance_requests_screen.dart';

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

  final request = AttendanceRequest(
    id: '2026-12-07_u1',
    uid: 'u1',
    empId: 'KIR001',
    staffName: 'Rahul Kumar',
    phone: '',
    date: '2026-12-07',
    status: AttendanceStatus.onDuty,
    station: 'Main gate',
    leaveFrom: null,
    leaveTo: null,
    reason: 'Bus late tha',
    state: AttendanceRequestState.pending,
    requestedAt: DateTime.utc(2026, 12, 7, 7, 30),
  );

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pendingAttendanceRequestsProvider.overrideWith(
            (ref) => Stream.value([request]),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const AttendanceRequestsScreen(admin: admin),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows pending request details and actions', (tester) async {
    await pumpScreen(tester);

    expect(find.text('Rahul Kumar'), findsOneWidget);
    expect(find.text('Main gate'), findsOneWidget);
    expect(find.text('Bus late tha'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    expect(find.text('Reject'), findsOneWidget);
  });

  testWidgets('reject asks for confirmation with a reason field', (
    tester,
  ) async {
    await pumpScreen(tester);

    await tester.tap(find.text('Reject'));
    await tester.pumpAndSettle();

    expect(find.text('Reject request?'), findsOneWidget);
    expect(find.text('Reason (optional)'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Reject request?'), findsNothing);
    expect(find.text('Rahul Kumar'), findsOneWidget);
  });
}
