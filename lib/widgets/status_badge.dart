import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../data/models/attendance_record.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});

  /// Null means attendance has not been marked.
  final AttendanceStatus? status;

  Color get _background => switch (status) {
    AttendanceStatus.onDuty => AppTheme.successBackground,
    AttendanceStatus.rest => AppTheme.restBackground,
    AttendanceStatus.leave => AppTheme.leaveBackground,
    null => AppTheme.warningBackground,
  };

  Color get _foreground => switch (status) {
    AttendanceStatus.onDuty => AppTheme.success,
    AttendanceStatus.rest => AppTheme.rest,
    AttendanceStatus.leave => AppTheme.leave,
    null => AppTheme.warning,
  };

  String get _label => status?.label ?? 'Not marked';

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: _background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _foreground.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: _foreground,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            _label,
            style: TextStyle(
              color: _foreground,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
