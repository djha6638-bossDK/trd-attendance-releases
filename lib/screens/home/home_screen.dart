import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/app_constants.dart';
import '../../core/date_utils.dart';
import '../../data/models/attendance_record.dart';
import '../../data/models/staff.dart';
import '../../providers/attendance_providers.dart';
import '../../providers/auth_providers.dart';
import '../../providers/firebase_providers.dart';
import '../../providers/reminder_providers.dart';
import '../../providers/sync_providers.dart';
import '../../providers/update_providers.dart';
import '../../services/reminder_service.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/month_calendar.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/update_card.dart';
import '../settings/reminder_settings_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staffAsync = ref.watch(currentStaffProvider);

    if (staffAsync.isLoading && !staffAsync.hasValue) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (staffAsync.hasError) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  color: AppTheme.muted,
                  size: 44,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Could not load your profile. Please check your connection.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => ref.invalidate(currentStaffProvider),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final staff = staffAsync.asData?.value;
    if (staff == null || !staff.active) {
      return const _UnavailableAccount();
    }

    if (staff.isAdmin) {
      return _AdminPlaceholder(staffName: staff.name);
    }

    return _HomeBody(staff: staff);
  }
}

class _HomeBody extends ConsumerWidget {
  const _HomeBody({required this.staff});

  final Staff staff;

  String _greeting() {
    final hour = AppDate.nowIst().hour;
    if (hour < 12) {
      return 'Good morning';
    }
    if (hour < 17) {
      return 'Good afternoon';
    }
    return 'Good evening';
  }

  Future<void> _openAttendanceSheet(BuildContext context, WidgetRef ref) async {
    final saved = await context.push<bool>('/attendance');
    if (saved != true || !context.mounted) {
      return;
    }

    final month = AppDate.monthStart(AppDate.todayIst());
    ref.invalidate(todayAttendanceProvider(staff.uid));
    ref.invalidate(monthAttendanceProvider((uid: staff.uid, month: month)));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Attendance saved.')));
  }

  Widget _buildDrawer(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(reminderSettingsProvider(staff.uid)).asData?.value ??
        ReminderSettings.defaults;
    final enabledTimes = [
      if (settings.first.enabled)
        AppDate.timeLabel(
          DateTime(2000, 1, 1, settings.first.hour, settings.first.minute),
        ),
      if (settings.second.enabled)
        AppDate.timeLabel(
          DateTime(2000, 1, 1, settings.second.hour, settings.second.minute),
        ),
    ];
    final reminderSummary = enabledTimes.isEmpty
        ? 'Reminders off'
        : enabledTimes.join(' • ');
    final restDaySummary = staff.restWeekday == null
        ? 'Not fixed'
        : 'Every ${staff.restDayLabel}';

    return Drawer(
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topRight: Radius.circular(16),
          bottomRight: Radius.circular(16),
        ),
      ),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppTheme.navy, AppTheme.teal],
              ),
            ),
            child: InkWell(
              onTap: () {
                Navigator.of(context).pop();
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (context.mounted) {
                    context.push('/profile');
                  }
                });
              },
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  MediaQuery.viewPaddingOf(context).top + 20,
                  20,
                  18,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const AppLogo(size: 52),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      AppConstants.appName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      staff.name,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.92),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '${staff.designation} • ${staff.empId}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.75),
                        fontSize: 12.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'MENU',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: AppTheme.muted,
                ),
              ),
            ),
          ),
          _DrawerTile(
            icon: Icons.notifications_active_outlined,
            title: 'Attendance reminder',
            subtitle: reminderSummary,
            onTap: () {
              Navigator.of(context).pop();
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (context.mounted) {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ReminderSettingsScreen(staff: staff),
                    ),
                  );
                }
              });
            },
          ),
          _DrawerTile(
            icon: Icons.bedtime_outlined,
            title: 'Set rest day',
            subtitle: restDaySummary,
            onTap: () {
              Navigator.of(context).pop();
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (context.mounted) {
                  _showRestDayDialog(context, ref);
                }
              });
            },
          ),
          const Expanded(child: SizedBox.shrink()),
          const Divider(height: 1, indent: 20, endIndent: 20),
          Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              14 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            child: Column(
              children: [
                Text(
                  'Made by ${AppConstants.developerName}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.ink.withValues(alpha: 0.72),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Version ${AppConstants.appVersion}',
                  style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAppInfo(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppLogo(size: 72),
            const SizedBox(height: 14),
            Text(
              AppConstants.appName,
              style: Theme.of(dialogContext).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Version ${AppConstants.appVersion}',
              style: Theme.of(
                dialogContext,
              ).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
            ),
            const SizedBox(height: 3),
            Text(
              AppConstants.appTagline,
              style: Theme.of(
                dialogContext,
              ).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
            ),
            const SizedBox(height: 14),
            const Divider(height: 1),
            const _InfoBlock(
              icon: Icons.person_outline_rounded,
              label: 'Made by',
              value: AppConstants.developerName,
            ),
            const _InfoBlock(
              icon: Icons.email_outlined,
              label: 'Email',
              value: AppConstants.developerEmail,
            ),
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: () => _copyDeveloperEmail(context),
              icon: const Icon(Icons.copy_rounded, size: 17),
              label: const Text('Copy email address'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _copyDeveloperEmail(BuildContext context) async {
    await Clipboard.setData(
      const ClipboardData(text: AppConstants.developerEmail),
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Email copied to clipboard.')),
      );
    }
  }

  Future<void> _showRestDayDialog(BuildContext context, WidgetRef ref) async {
    var selected = staff.restDay;
    final picked = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Rest day'),
        content: StatefulBuilder(
          builder: (context, setDialogState) => SingleChildScrollView(
            child: SizedBox(
              width: 320,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final key in Staff.allRestDayKeys)
                    ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      title: Text(Staff.labelForRestDay(key)),
                      trailing: Icon(
                        selected == key
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        color: selected == key ? AppTheme.navy : AppTheme.muted,
                      ),
                      onTap: () => setDialogState(() => selected = key),
                    ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(selected),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (picked == null || picked == staff.restDay || !context.mounted) {
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(staffRepositoryProvider).updateRestDay(staff.uid, picked);
    } catch (error) {
      debugPrint('Could not update rest day: $error');
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not update rest day. Please try again.'),
        ),
      );
      return;
    }
    ref.invalidate(currentStaffProvider);
    final updatedStaff = staff.copyWith(restDay: picked);

    // If the new rest day is today and today is still unmarked, mark it
    // Rest right away instead of waiting for the next app launch.
    final today = AppDate.todayIst();
    if (updatedStaff.isRestDay(today)) {
      try {
        final repository = ref.read(attendanceRepositoryProvider);
        final existing = await repository.getToday(staff.uid);
        if (existing == null) {
          await repository.saveToday(
            staff: updatedStaff,
            status: AttendanceStatus.rest,
            isNew: true,
          );
          final month = AppDate.monthStart(today);
          ref.invalidate(todayAttendanceProvider(staff.uid));
          ref.invalidate(
            monthAttendanceProvider((uid: staff.uid, month: month)),
          );
        }
      } catch (error) {
        debugPrint('Could not auto-mark rest day: $error');
      }
    }

    await refreshReminders(
      service: ref.read(reminderServiceProvider),
      repository: ref.read(attendanceRepositoryProvider),
      staff: updatedStaff,
    );
    if (context.mounted) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Rest day updated.')),
      );
    }
  }

  void _showDayDetail(
    BuildContext context,
    WidgetRef ref,
    DateTime date,
    AttendanceRecord? record,
  ) {
    final isToday = AppDate.isSameDay(date, AppDate.todayIst());
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.white,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => _DayDetailSheet(
        date: date,
        record: record,
        isToday: isToday,
        onMark: () {
          Navigator.of(sheetContext).pop();
          _openAttendanceSheet(context, ref);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = AppDate.todayIst();
    final month = AppDate.monthStart(today);

    final todayAsync = ref.watch(todayAttendanceProvider(staff.uid));
    final monthAsync = ref.watch(
      monthAttendanceProvider((uid: staff.uid, month: month)),
    );

    final records = monthAsync.asData?.value ?? const <AttendanceRecord>[];
    final recordsByDate = {for (final record in records) record.date: record};

    // Month summary counts for the calendar legend. Unmarked days only
    // count up to today; future leave records don't affect it.
    final onDutyCount = records
        .where((record) => record.status == AttendanceStatus.onDuty)
        .length;
    final restCount = records
        .where((record) => record.status == AttendanceStatus.rest)
        .length;
    final leaveCount = records
        .where((record) => record.status == AttendanceStatus.leave)
        .length;
    final markedUpToToday = records.where((record) {
      final date = DateTime.tryParse(record.date);
      return date != null && !date.isAfter(today);
    }).length;
    final unmarkedCount = today.day - markedUpToToday;

    // Once today is marked On duty or Rest, the today card has done its job
    // and stays hidden. It remains visible while unmarked (so staff can
    // mark) and throughout Leave days.
    final todayRecord = todayAsync.asData?.value;
    final hideTodayCard =
        todayRecord != null && todayRecord.status != AttendanceStatus.leave;

    // Newer GitHub release, when there is one (null while checking, when
    // offline, and when the user dismissed this version).
    final updateInfo = ref.watch(updateCheckProvider).asData?.value;

    return Scaffold(
      drawer: _buildDrawer(context, ref),
      appBar: AppBar(
        titleSpacing: 8,
        title: const Row(
          children: [
            AppLogo(size: 32),
            SizedBox(width: 10),
            Text(AppConstants.appName),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline_rounded),
            tooltip: 'App info',
            onPressed: () => _showAppInfo(context),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: GestureDetector(
              onTap: () => context.push('/profile'),
              child: CircleAvatar(
                radius: 20,
                backgroundColor: AppTheme.navy,
                child: Text(
                  staff.initials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(updateCheckProvider);
            final refreshed = await ref
                .read(syncControllerProvider)
                .refreshAll(staff.uid, month);
            if (!refreshed && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Could not refresh. Showing saved data.'),
                ),
              );
            }
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              if (updateInfo != null) ...[
                UpdateCard(info: updateInfo),
                const SizedBox(height: 16),
              ],
              Text(
                '${_greeting()},',
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(color: AppTheme.muted),
              ),
              const SizedBox(height: 2),
              Text(
                staff.firstName,
                style: Theme.of(context).textTheme.displaySmall,
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  const Icon(
                    Icons.calendar_today_rounded,
                    size: 16,
                    color: AppTheme.muted,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppDate.fullDate(today),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppTheme.muted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              if (!hideTodayCard) ...[
                const SizedBox(height: 20),
                _TodayCard(
                  attendance: todayAsync,
                  onMark: () => _openAttendanceSheet(context, ref),
                  onRetry: () =>
                      ref.invalidate(todayAttendanceProvider(staff.uid)),
                ),
                const SizedBox(height: 26),
              ],
              Row(
                children: [
                  Text(
                    'This month',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const Spacer(),
                  Text(
                    AppDate.monthLabel(month),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppTheme.muted,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: Column(
                    children: [
                      if (monthAsync.isLoading && !monthAsync.hasValue)
                        const SizedBox(
                          height: 280,
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (monthAsync.hasError)
                        _MonthError(
                          onRetry: () => ref.invalidate(
                            monthAttendanceProvider((
                              uid: staff.uid,
                              month: month,
                            )),
                          ),
                        )
                      else
                        MonthCalendar(
                          month: month,
                          recordsByDate: recordsByDate,
                          today: today,
                          onDayTap: (date) => _showDayDetail(
                            context,
                            ref,
                            date,
                            recordsByDate[AppDate.key(date)],
                          ),
                        ),
                      const SizedBox(height: 12),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 16,
                        runSpacing: 8,
                        children: [
                          _LegendItem(
                            color: AppTheme.success,
                            label: 'On duty $onDutyCount',
                          ),
                          _LegendItem(
                            color: AppTheme.rest,
                            label: 'Rest $restCount',
                          ),
                          _LegendItem(
                            color: AppTheme.leave,
                            label: 'Leave $leaveCount',
                          ),
                          _LegendItem(
                            color: AppTheme.line,
                            label: 'Not marked $unmarkedCount',
                            outlined: true,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Attendance is recorded in IST. Backdated entries are added '
                'by the office.',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DrawerTile extends StatelessWidget {
  const _DrawerTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: AppTheme.restBackground,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.line),
        ),
        child: Icon(icon, color: AppTheme.navy, size: 21),
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AppTheme.ink,
        ),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
            ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        color: AppTheme.muted,
        size: 22,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      onTap: onTap,
    );
  }
}

/// Label-above-value info row used in the app-info dialog. Unlike a
/// label/value row, the value gets the full width, so long values such as
/// an email address never break mid-word.
class _InfoBlock extends StatelessWidget {
  const _InfoBlock({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: AppTheme.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  value,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.attendance,
    required this.onMark,
    required this.onRetry,
  });

  final AsyncValue<AttendanceRecord?> attendance;
  final VoidCallback onMark;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (attendance.isLoading && !attendance.hasValue) {
      return const Card(
        child: SizedBox(
          height: 190,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (attendance.hasError && !attendance.hasValue) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                color: AppTheme.muted,
                size: 36,
              ),
              const SizedBox(height: 10),
              const Text(
                'Could not load today\'s attendance.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              TextButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }

    final record = attendance.asData?.value;
    final status = record?.status;
    final icon = switch (status) {
      AttendanceStatus.onDuty => Icons.engineering_outlined,
      AttendanceStatus.rest => Icons.weekend_outlined,
      AttendanceStatus.leave => Icons.event_note_outlined,
      null => Icons.assignment_outlined,
    };
    final accent = switch (status) {
      AttendanceStatus.onDuty => AppTheme.success,
      AttendanceStatus.rest => AppTheme.rest,
      AttendanceStatus.leave => AppTheme.leave,
      null => AppTheme.warning,
    };
    final background = switch (status) {
      AttendanceStatus.onDuty => AppTheme.successBackground,
      AttendanceStatus.rest => AppTheme.restBackground,
      AttendanceStatus.leave => AppTheme.leaveBackground,
      null => AppTheme.warningBackground,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: accent, size: 25),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Today\'s attendance',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      StatusBadge(status: status),
                    ],
                  ),
                ),
                if (record?.markedAt != null)
                  Text(
                    AppDate.instantTimeLabel(record!.markedAt!),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.muted,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (record == null)
              Text(
                'Mark today as on duty, rest or leave. If you are on '
                'duty, enter the place where you are working.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppTheme.muted,
                  height: 1.55,
                ),
              )
            else ...[
              if (record.isOnDuty && record.hasStation)
                _InfoRow(
                  icon: Icons.place_outlined,
                  label: 'Working station',
                  value: record.station!,
                ),
              _InfoRow(
                icon: Icons.schedule_rounded,
                label: 'Marked at',
                value: record.markedAt == null
                    ? 'Just now'
                    : AppDate.instantTimeLabel(record.markedAt!),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onMark,
                icon: Icon(
                  record == null
                      ? Icons.fact_check_outlined
                      : Icons.edit_outlined,
                  size: 20,
                ),
                label: Text(
                  record == null ? 'Mark attendance' : 'Update today\'s entry',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 17, color: AppTheme.muted),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: AppTheme.muted,
            ),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.color,
    required this.label,
    this.outlined = false,
  });

  final Color color;
  final String label;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: outlined ? Colors.transparent : color,
            shape: BoxShape.circle,
            border: outlined ? Border.all(color: color) : null,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: AppTheme.muted,
          ),
        ),
      ],
    );
  }
}

class _MonthError extends StatelessWidget {
  const _MonthError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 280,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              color: AppTheme.muted,
              size: 32,
            ),
            const SizedBox(height: 10),
            const Text(
              'Could not load this month\'s attendance.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppTheme.muted),
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

class _DayDetailSheet extends StatelessWidget {
  const _DayDetailSheet({
    required this.date,
    required this.record,
    required this.isToday,
    required this.onMark,
  });

  final DateTime date;
  final AttendanceRecord? record;
  final bool isToday;
  final VoidCallback onMark;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    AppDate.fullDate(date),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (record != null) StatusBadge(status: record!.status),
              ],
            ),
            const SizedBox(height: 18),
            if (record == null) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  width: 64,
                  height: 64,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppTheme.warningBackground,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(
                    Icons.event_busy_outlined,
                    color: AppTheme.warning,
                    size: 30,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'No attendance marked',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                isToday
                    ? 'You have not marked your attendance for today.'
                    : 'No entry was saved for this day. Backdated entries '
                          'can only be added by the office.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppTheme.muted,
                  height: 1.55,
                ),
              ),
              if (isToday) ...[
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: onMark,
                  icon: const Icon(Icons.fact_check_outlined, size: 20),
                  label: const Text('Mark attendance'),
                ),
              ],
            ] else ...[
              if (record!.isOnDuty && record!.hasStation)
                _DetailRow(
                  icon: Icons.place_outlined,
                  label: 'Working station',
                  value: record!.station!,
                ),
              _DetailRow(
                icon: Icons.schedule_rounded,
                label: 'Marked at',
                value: record!.markedAt == null
                    ? 'Just now'
                    : AppDate.instantTimeLabel(record!.markedAt!),
              ),
              if (record!.updatedAt != null)
                _DetailRow(
                  icon: Icons.update_rounded,
                  label: 'Last updated',
                  value: AppDate.instantTimeLabel(record!.updatedAt!),
                ),
              if (isToday) ...[
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: onMark,
                  icon: const Icon(Icons.edit_outlined, size: 19),
                  label: const Text('Update today\'s entry'),
                ),
              ] else ...[
                const SizedBox(height: 10),
                Text(
                  'Entries for past days are locked. Contact the office for a '
                  'correction.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(icon, size: 19, color: AppTheme.muted),
          const SizedBox(width: 10),
          Text(
            label,
            style: const TextStyle(fontSize: 13.5, color: AppTheme.muted),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppTheme.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UnavailableAccount extends ConsumerWidget {
  const _UnavailableAccount();

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    await ref.read(reminderServiceProvider).cancelAllReminders();
    await ref.read(authRepositoryProvider).signOut();
    ref.invalidate(authStateProvider);
    ref.invalidate(currentStaffProvider);
    if (context.mounted) {
      context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppConstants.appName)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.gpp_maybe_rounded,
                color: AppTheme.danger,
                size: 48,
              ),
              const SizedBox(height: 16),
              const Text(
                'Your staff account is not active. Please contact your office in-charge.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              OutlinedButton(
                onPressed: () => _signOut(context, ref),
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdminPlaceholder extends ConsumerWidget {
  const _AdminPlaceholder({required this.staffName});

  final String staffName;

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    await ref.read(authRepositoryProvider).signOut();
    ref.invalidate(authStateProvider);
    ref.invalidate(currentStaffProvider);
    if (context.mounted) {
      context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppConstants.appName)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppTheme.restBackground,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const Icon(
                    Icons.admin_panel_settings_outlined,
                    color: AppTheme.navy,
                    size: 40,
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  'Welcome, $staffName',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                Text(
                  'The admin dashboard will be available in the admin phase. '
                  'Staff attendance features are being built first.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppTheme.muted,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 24),
                OutlinedButton(
                  onPressed: () => _signOut(context, ref),
                  child: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
