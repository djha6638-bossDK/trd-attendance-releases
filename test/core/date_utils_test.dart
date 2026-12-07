import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/core/date_utils.dart';

void main() {
  group('AppDate', () {
    test('formats date keys and month bounds', () {
      expect(AppDate.key(DateTime(2026, 1, 5)), '2026-01-05');
      expect(AppDate.monthStart(DateTime(2026, 12, 21)), DateTime(2026, 12));
      expect(AppDate.nextMonthStart(DateTime(2026, 12, 21)), DateTime(2027, 1));
    });

    test('knows days in month', () {
      expect(AppDate.daysInMonth(DateTime(2026, 2)), 28);
      expect(AppDate.daysInMonth(DateTime(2028, 2)), 29);
      expect(AppDate.daysInMonth(DateTime(2026, 12)), 31);
    });

    test('converts a UTC instant to an IST time label', () {
      final instant = DateTime.utc(2026, 12, 5, 3, 45);
      expect(AppDate.instantTimeLabel(instant), '09:15 AM');
    });
  });
}
