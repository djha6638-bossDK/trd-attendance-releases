import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../core/date_utils.dart';
import '../data/models/attendance_record.dart';

/// Month grid for attendance. Shows every day of the month; future days are
/// disabled. Only days up to today can be tapped.
class MonthCalendar extends StatelessWidget {
  const MonthCalendar({
    super.key,
    required this.month,
    required this.recordsByDate,
    required this.today,
    required this.onDayTap,
  });

  final DateTime month;
  final Map<String, AttendanceRecord> recordsByDate;
  final DateTime today;
  final ValueChanged<DateTime> onDayTap;

  static const List<String> _weekdays = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  @override
  Widget build(BuildContext context) {
    final daysInMonth = AppDate.daysInMonth(month);
    final leading = DateTime(month.year, month.month).weekday - 1;
    final totalCells = leading + daysInMonth;
    final rows = (totalCells / 7).ceil();

    return Column(
      children: [
        Row(
          children: [
            for (final day in _weekdays)
              Expanded(
                child: Center(
                  child: Text(
                    day,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.muted,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: rows * 7,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            childAspectRatio: 1.12,
          ),
          itemBuilder: (context, index) {
            final dayNumber = index - leading + 1;
            if (dayNumber < 1 || dayNumber > daysInMonth) {
              return const SizedBox.shrink();
            }

            final date = DateTime(month.year, month.month, dayNumber);
            final isFuture = date.isAfter(today);
            final isToday = AppDate.isSameDay(date, today);
            final record = recordsByDate[AppDate.key(date)];

            return _DayCell(
              date: date,
              record: record,
              isToday: isToday,
              isFuture: isFuture,
              onTap: isFuture ? null : () => onDayTap(date),
            );
          },
        ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.record,
    required this.isToday,
    required this.isFuture,
    required this.onTap,
  });

  final DateTime date;
  final AttendanceRecord? record;
  final bool isToday;
  final bool isFuture;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Color background;
    final Color foreground;
    final Color? dotColor;

    if (record != null) {
      background = switch (record!.status) {
        AttendanceStatus.onDuty => AppTheme.successBackground,
        AttendanceStatus.rest => AppTheme.restBackground,
        AttendanceStatus.leave => AppTheme.leaveBackground,
      };
      foreground = switch (record!.status) {
        AttendanceStatus.onDuty => AppTheme.success,
        AttendanceStatus.rest => AppTheme.rest,
        AttendanceStatus.leave => AppTheme.leave,
      };
      dotColor = foreground;
    } else if (isFuture) {
      background = Colors.transparent;
      foreground = AppTheme.muted.withValues(alpha: 0.5);
      dotColor = null;
    } else {
      background = AppTheme.background;
      foreground = AppTheme.muted;
      dotColor = null;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(12),
            border: isToday
                ? Border.all(color: AppTheme.navy, width: 1.6)
                : Border.all(
                    color: record == null && !isFuture
                        ? AppTheme.line
                        : Colors.transparent,
                  ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${date.day}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                  color: isToday ? AppTheme.navy : foreground,
                ),
              ),
              const SizedBox(height: 3),
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: dotColor ?? Colors.transparent,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
