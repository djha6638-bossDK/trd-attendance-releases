import 'package:intl/intl.dart';

/// Date helpers for the app. Attendance is tracked in Indian Standard Time
/// (UTC+05:30), independent of the phone's timezone.
class AppDate {
  AppDate._();

  static const Duration istOffset = Duration(hours: 5, minutes: 30);

  static final DateFormat _keyFormat = DateFormat('yyyy-MM-dd');
  static final DateFormat _monthLabelFormat = DateFormat('MMMM yyyy');
  static final DateFormat _fullDateFormat = DateFormat('EEEE, d MMMM yyyy');
  static final DateFormat _shortDateFormat = DateFormat('d MMM yyyy');
  static final DateFormat _weekdayFormat = DateFormat('EEE');
  static final DateFormat _timeFormat = DateFormat('hh:mm a');

  /// Current wall-clock time in IST.
  static DateTime nowIst() => DateTime.now().toUtc().add(istOffset);

  /// Today's date in IST, normalised to midnight.
  static DateTime todayIst() {
    final now = nowIst();
    return DateTime(now.year, now.month, now.day);
  }

  /// Firestore-friendly date key, e.g. `2026-12-05`.
  static String key(DateTime date) => _keyFormat.format(date);

  static String todayKey() => key(todayIst());

  static DateTime parseKey(String value) => DateTime.parse(value);

  static DateTime monthStart(DateTime date) => DateTime(date.year, date.month);

  /// First day of the following month. Used as an exclusive range end.
  static DateTime nextMonthStart(DateTime date) =>
      DateTime(date.year, date.month + 1);

  static DateTime previousMonth(DateTime date) =>
      DateTime(date.year, date.month - 1);

  static DateTime nextMonth(DateTime date) =>
      DateTime(date.year, date.month + 1);

  static int daysInMonth(DateTime date) =>
      DateTime(date.year, date.month + 1, 0).day;

  static bool isSameMonth(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month;

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static bool isToday(String dateKey) => dateKey == todayKey();

  static bool isFuture(DateTime date) =>
      date.isAfter(DateTime(todayIst().year, todayIst().month, todayIst().day));

  static String monthLabel(DateTime date) => _monthLabelFormat.format(date);

  static String fullDate(DateTime date) => _fullDateFormat.format(date);

  static String shortDate(DateTime date) => _shortDateFormat.format(date);

  static String weekdayShort(DateTime date) => _weekdayFormat.format(date);

  static String timeLabel(DateTime date) => _timeFormat.format(date);

  /// Formats a real-world instant (for example a Firestore timestamp) in IST,
  /// regardless of the phone's timezone.
  static String instantTimeLabel(DateTime instant) =>
      _timeFormat.format(instant.toUtc().add(istOffset));

  static String monthKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}';

  static String initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return '?';
    }
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }
}
