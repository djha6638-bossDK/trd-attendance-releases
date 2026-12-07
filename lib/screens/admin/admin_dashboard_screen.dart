import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/app_constants.dart';
import '../../core/date_utils.dart';
import '../../data/models/attendance_record.dart';
import '../../data/models/staff.dart';
import '../../data/models/staff_today_status.dart';
import '../../providers/admin_providers.dart';
import '../../providers/attendance_providers.dart';
import '../../providers/firebase_providers.dart';
import '../../providers/settings_providers.dart';
import '../../providers/update_providers.dart';
import '../../widgets/app_info_dialog.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/drawer_tile.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/update_card.dart';
import 'attendance_deadline_screen.dart';
import 'attendance_requests_screen.dart';
import 'hidden_staff_screen.dart';

/// Admin home: today's attendance for every staff member at a glance.
/// Admins never mark attendance themselves, so there is no attendance
/// sheet here — just the joined staff list with today's status per person.
class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({required this.staff, super.key});

  final Staff staff;

  @override
  ConsumerState<AdminDashboardScreen> createState() =>
      _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  String _query = '';

  /// Status filter for the staff list. Always starts at 'all' when the
  /// dashboard opens (never persisted).
  String _filter = 'all';

  Staff get staff => widget.staff;

  Future<void> _refresh() async {
    ref.invalidate(adminStaffListProvider(staff.uid));
    ref.invalidate(adminTodayAttendanceProvider(AppDate.todayKey()));
    ref.invalidate(updateCheckProvider);
    ref.invalidate(appSettingsProvider);
    try {
      await ref
          .refresh(adminDashboardProvider(staff.uid).future)
          .then((_) {}, onError: (_) {});
    } catch (_) {
      // The provider error state shows its own retry affordance.
    }
  }

  void _showDetail(BuildContext context, StaffTodayStatus row) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.white,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _StaffDetailSheet(admin: staff, row: row),
    );
  }

  Widget _buildAdminDrawer(BuildContext context, AdminDashboardData? data) {
    final hiddenCount = data?.hidden.length ?? 0;
    final deadlineSettings = ref.watch(appSettingsProvider).asData?.value;
    final deadlineSubtitle =
        deadlineSettings != null && deadlineSettings.cutoffEnabled
        ? 'Until ${deadlineSettings.cutoffLabel}'
        : 'Off';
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
                      'Admin • ${staff.empId}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.75),
                        fontSize: 12,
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
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                DrawerTile(
                  icon: Icons.visibility_off_outlined,
                  title: 'Hidden staff',
                  subtitle: hiddenCount == 0
                      ? 'None hidden'
                      : '$hiddenCount hidden',
                  onTap: () {
                    Navigator.of(context).pop();
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (context.mounted) {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => HiddenStaffScreen(admin: staff),
                          ),
                        );
                      }
                    });
                  },
                ),
                DrawerTile(
                  icon: Icons.schedule_rounded,
                  title: 'Attendance deadline',
                  subtitle: deadlineSubtitle,
                  onTap: () {
                    Navigator.of(context).pop();
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (context.mounted) {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                AttendanceDeadlineScreen(admin: staff),
                          ),
                        );
                      }
                    });
                  },
                ),
                DrawerTile(
                  icon: Icons.info_outline_rounded,
                  title: 'App info',
                  subtitle: 'Version ${AppConstants.appVersion}',
                  onTap: () {
                    Navigator.of(context).pop();
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (context.mounted) {
                        showAppInfoDialog(context);
                      }
                    });
                  },
                ),
                DrawerTile(
                  icon: Icons.system_update_outlined,
                  title: 'Check for updates',
                  subtitle: 'Current version ${AppConstants.appVersion}',
                  onTap: () {
                    Navigator.of(context).pop();
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (context.mounted) {
                        checkForUpdatesNow(context, ref);
                      }
                    });
                  },
                ),
              ],
            ),
          ),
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
                    fontSize: 12,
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

  @override
  Widget build(BuildContext context) {
    final dashboardAsync = ref.watch(adminDashboardProvider(staff.uid));
    final data = dashboardAsync.asData?.value;
    final visible = data?.visible ?? const <StaffTodayStatus>[];

    final query = _query.trim().toLowerCase();
    final byStatus = switch (_filter) {
      'rest' => visible.where((row) => row.isRest).toList(),
      'leave' => visible.where((row) => row.isLeave).toList(),
      'notMarked' => visible.where((row) => !row.isMarked).toList(),
      _ => visible,
    };
    final filtered = query.isEmpty
        ? byStatus
        : byStatus
              .where(
                (row) =>
                    row.staff.name.toLowerCase().contains(query) ||
                    row.staff.empId.toLowerCase().contains(query) ||
                    row.staff.designation.toLowerCase().contains(query),
              )
              .toList();

    // Same in-app update offer as the staff home — admins update too.
    final updateInfo = ref.watch(updateCheckProvider).asData?.value;
    final pendingCount =
        ref.watch(pendingAttendanceRequestsProvider).asData?.value.length ?? 0;

    final marked = visible.where((row) => row.isMarked).length;
    final onDuty = visible.where((row) => row.isOnDuty).length;
    final rest = visible.where((row) => row.isRest).length;
    final leave = visible.where((row) => row.isLeave).length;

    return Scaffold(
      drawer: _buildAdminDrawer(context, data),
      appBar: AppBar(
        titleSpacing: 8,
        title: Row(
          children: [
            const AppLogo(size: 32),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                staff.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppTheme.dangerBackground,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: AppTheme.danger.withValues(alpha: 0.35),
                ),
              ),
              child: const Text(
                'ADMIN',
                style: TextStyle(
                  color: AppTheme.danger,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  height: 1,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Attendance requests',
            icon: Badge(
              isLabelVisible: pendingCount > 0,
              label: Text('$pendingCount'),
              backgroundColor: AppTheme.danger,
              child: Icon(
                pendingCount > 0
                    ? Icons.notifications_active_outlined
                    : Icons.notifications_none_outlined,
                color: pendingCount > 0 ? AppTheme.danger : AppTheme.teal,
              ),
            ),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => AttendanceRequestsScreen(admin: staff),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.info_outline_rounded),
            tooltip: 'App info',
            onPressed: () => showAppInfoDialog(context),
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
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
            children: [
              if (updateInfo != null) ...[
                UpdateCard(info: updateInfo),
                const SizedBox(height: 16),
              ],
              const SizedBox(height: 2),
              if (dashboardAsync.isLoading && data == null) ...[
                const SizedBox(height: 140),
                const Center(child: CircularProgressIndicator()),
              ] else if (dashboardAsync.hasError && data == null) ...[
                const SizedBox(height: 80),
                const Icon(
                  Icons.cloud_off_rounded,
                  color: AppTheme.muted,
                  size: 44,
                ),
                const SizedBox(height: 16),
                Text(
                  'Could not load staff attendance. Check your connection.',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () => _refresh(),
                  child: const Text('Try again'),
                ),
              ] else ...[
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppTheme.navy, AppTheme.teal],
                    ),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 11),
                    child: Column(
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    "Today's attendance",
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    AppDate.fullDate(AppDate.todayIst()),
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.75,
                                      ),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '$marked/${visible.length}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'marked',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.75),
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: visible.isEmpty
                                ? 0
                                : marked / visible.length,
                            minHeight: 6,
                            backgroundColor: Colors.white.withValues(
                              alpha: 0.25,
                            ),
                            valueColor: const AlwaysStoppedAnimation(
                              Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            _SummaryStat(
                              value: '${visible.length}',
                              label: 'Total staff',
                              valueColor: Colors.white,
                              labelColor: Colors.white.withValues(alpha: 0.75),
                            ),
                            _SummaryStat(
                              value: '$marked',
                              label: 'Marked',
                              valueColor: Colors.white,
                              labelColor: Colors.white.withValues(alpha: 0.75),
                            ),
                            _SummaryStat(
                              value: '${visible.length - marked}',
                              label: 'Not marked',
                              valueColor: const Color(0xFFFFC978),
                              labelColor: Colors.white.withValues(alpha: 0.75),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Divider(
                          height: 1,
                          color: Colors.white.withValues(alpha: 0.18),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 16,
                          runSpacing: 6,
                          children: [
                            _BreakdownItem(
                              color: const Color(0xFF4ADE80),
                              label: 'On duty $onDuty',
                            ),
                            _BreakdownItem(
                              color: const Color(0xFFCBD5E1),
                              label: 'Rest $rest',
                            ),
                            _BreakdownItem(
                              color: const Color(0xFFC4B5FD),
                              label: 'Leave $leave',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (visible.isNotEmpty && marked == visible.length) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.successBackground,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppTheme.success.withValues(alpha: 0.3),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          color: AppTheme.success,
                          size: 19,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'All staff marked today',
                            style: TextStyle(
                              color: AppTheme.success,
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                TextField(
                  onChanged: (value) => setState(() => _query = value),
                  decoration: const InputDecoration(
                    hintText: 'Search name or employee ID',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text(
                      'Staff list',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const Spacer(),
                    Text(
                      '${filtered.length} shown',
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Filter staff',
                      icon: const Icon(
                        Icons.filter_list_rounded,
                        color: AppTheme.navy,
                        size: 21,
                      ),
                      initialValue: _filter,
                      onSelected: (value) => setState(() => _filter = value),
                      itemBuilder: (context) => [
                        for (final option in [
                          ('all', 'All staff', Icons.people_outline),
                          ('rest', 'Rest staff', Icons.bedtime_outlined),
                          ('leave', 'Leave staff', Icons.event_note_outlined),
                          ('notMarked', 'Not marked', Icons.schedule_rounded),
                        ])
                          PopupMenuItem<String>(
                            value: option.$1,
                            child: Row(
                              children: [
                                Icon(
                                  option.$3,
                                  size: 19,
                                  color: AppTheme.muted,
                                ),
                                const SizedBox(width: 10),
                                Expanded(child: Text(option.$2)),
                                if (_filter == option.$1)
                                  const Icon(
                                    Icons.check_rounded,
                                    size: 18,
                                    color: AppTheme.navy,
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (filtered.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: Text(
                      query.isEmpty
                          ? 'No staff yet. Staff will appear here after '
                                'they sign up.'
                          : 'No staff matches your search.',
                      textAlign: TextAlign.center,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
                    ),
                  )
                else
                  for (final row in filtered) ...[
                    _AdminStaffTile(
                      row: row,
                      onTap: () => _showDetail(context, row),
                    ),
                    const SizedBox(height: 10),
                  ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BreakdownItem extends StatelessWidget {
  const _BreakdownItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.88),
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.value,
    required this.label,
    this.valueColor,
    this.labelColor,
  });

  final String value;
  final String label;
  final Color? valueColor;
  final Color? labelColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: valueColor ?? AppTheme.ink,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: labelColor ?? AppTheme.muted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Highlighted duty pill shown next to the staff name: the duty location
/// when on duty, otherwise the day's status (Rest / Leave / Not marked).
class _DutyPill extends StatelessWidget {
  const _DutyPill({required this.row});

  final StaffTodayStatus row;

  @override
  Widget build(BuildContext context) {
    final staff = row.staff;
    if (!staff.active) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: AppTheme.background,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppTheme.line),
        ),
        child: const Text(
          'Inactive',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppTheme.muted,
          ),
        ),
      );
    }

    final (background, foreground, icon, label) = switch (row.today?.status) {
      AttendanceStatus.onDuty => (
        AppTheme.successBackground,
        AppTheme.success,
        Icons.place_outlined,
        row.station ?? 'On duty',
      ),
      AttendanceStatus.rest => (
        AppTheme.restBackground,
        AppTheme.rest,
        Icons.bedtime_outlined,
        'Rest',
      ),
      AttendanceStatus.leave => (
        AppTheme.leaveBackground,
        AppTheme.leave,
        Icons.event_note_outlined,
        'Leave',
      ),
      null => (
        AppTheme.warningBackground,
        AppTheme.warning,
        Icons.schedule_rounded,
        'Not marked',
      ),
    };

    return Container(
      constraints: const BoxConstraints(maxWidth: 170),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: foreground.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: foreground),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foreground,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminStaffTile extends StatelessWidget {
  const _AdminStaffTile({required this.row, required this.onTap});

  final StaffTodayStatus row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final staff = row.staff;
    final (avatarBg, avatarFg) = switch (row.today?.status) {
      AttendanceStatus.onDuty => (AppTheme.successBackground, AppTheme.success),
      AttendanceStatus.rest => (AppTheme.restBackground, AppTheme.rest),
      AttendanceStatus.leave => (AppTheme.leaveBackground, AppTheme.leave),
      null => (AppTheme.warningBackground, AppTheme.warning),
    };

    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: staff.active ? avatarBg : AppTheme.background,
                child: Text(
                  staff.initials,
                  style: TextStyle(
                    color: staff.active ? avatarFg : AppTheme.muted,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            staff.name,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.ink,
                              height: 1.15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        _DutyPill(row: row),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      staff.designation,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.muted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Emp no. ${staff.empId}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.muted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 2),
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppTheme.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StaffDetailSheet extends ConsumerWidget {
  const _StaffDetailSheet({required this.admin, required this.row});

  final Staff admin;
  final StaffTodayStatus row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staff = row.staff;
    final today = row.today;
    final month = AppDate.monthStart(AppDate.todayIst());
    final monthAsync = ref.watch(
      adminStaffMonthProvider((uid: staff.uid, month: month)),
    );
    final monthRecords = monthAsync.asData?.value;
    final monthCounts = monthRecords == null
        ? null
        : (
            monthRecords
                .where((r) => r.status == AttendanceStatus.onDuty)
                .length,
            monthRecords.where((r) => r.status == AttendanceStatus.rest).length,
            monthRecords
                .where((r) => r.status == AttendanceStatus.leave)
                .length,
          );

    // Full leave range around today (may cross a month boundary), shown
    // when this staff member is on leave today.
    final previousMonthAsync = ref.watch(
      adminStaffMonthProvider((
        uid: staff.uid,
        month: AppDate.previousMonth(month),
      )),
    );
    final nextMonthAsync = ref.watch(
      adminStaffMonthProvider((
        uid: staff.uid,
        month: AppDate.nextMonthStart(month),
      )),
    );
    String? leaveRangeLabel;
    if (today?.isLeave ?? false) {
      final recordsByDate = <String, AttendanceRecord>{};
      for (final records in [
        previousMonthAsync.asData?.value,
        monthRecords,
        nextMonthAsync.asData?.value,
      ]) {
        if (records == null) {
          continue;
        }
        for (final record in records) {
          recordsByDate[record.date] = record;
        }
      }
      final leaveDates = recordsByDate.values
          .where((record) => record.isLeave)
          .map((record) => record.date)
          .toSet();
      final todayDate = AppDate.todayIst();
      var start = todayDate;
      while (leaveDates.contains(
        AppDate.key(DateTime(start.year, start.month, start.day - 1)),
      )) {
        start = DateTime(start.year, start.month, start.day - 1);
      }
      var end = todayDate;
      while (leaveDates.contains(
        AppDate.key(DateTime(end.year, end.month, end.day + 1)),
      )) {
        end = DateTime(end.year, end.month, end.day + 1);
      }
      if (AppDate.isSameDay(start, end)) {
        leaveRangeLabel = AppDate.shortDate(start);
      } else if (start.year == end.year) {
        final dayMonth = DateFormat('d MMM');
        leaveRangeLabel =
            '${dayMonth.format(start)} to ${dayMonth.format(end)} ${end.year}';
      } else {
        leaveRangeLabel =
            '${AppDate.shortDate(start)} to ${AppDate.shortDate(end)}';
      }
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: AppTheme.navy,
                    child: Text(
                      staff.initials,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          staff.name,
                          style: Theme.of(context).textTheme.titleLarge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${staff.designation} • ${staff.empId}',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: AppTheme.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  const Icon(
                    Icons.fact_check_outlined,
                    size: 19,
                    color: AppTheme.muted,
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    "Today's attendance",
                    style: TextStyle(fontSize: 13.5, color: AppTheme.muted),
                  ),
                  const Spacer(),
                  if (!staff.active)
                    const Text(
                      'Inactive account',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.muted,
                      ),
                    )
                  else
                    StatusBadge(status: today?.status),
                ],
              ),
              if (row.station != null) ...[
                const SizedBox(height: 14),
                _DetailLine(
                  icon: Icons.place_outlined,
                  label: 'Duty location',
                  value: row.station!,
                ),
              ],
              if (today?.markedAt != null) ...[
                const SizedBox(height: 14),
                _DetailLine(
                  icon: Icons.schedule_rounded,
                  label: 'Marked at',
                  value: AppDate.instantTimeLabel(today!.markedAt!),
                ),
              ],
              if (leaveRangeLabel != null) ...[
                const SizedBox(height: 14),
                _DetailLine(
                  icon: Icons.date_range_outlined,
                  label: 'Leave dates',
                  value: leaveRangeLabel,
                  fitToLine: true,
                ),
              ],
              const SizedBox(height: 18),
              const Divider(height: 1),
              const SizedBox(height: 14),
              Text('This month', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 6),
              if (monthCounts == null)
                Text(
                  monthAsync.hasError
                      ? 'Could not load month attendance.'
                      : 'Loading...',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
                )
              else
                Text(
                  'On duty ${monthCounts.$1} • Rest ${monthCounts.$2} • '
                  'Leave ${monthCounts.$3}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.ink,
                  ),
                ),
              const SizedBox(height: 22),
              OutlinedButton.icon(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final navigator = Navigator.of(context);
                  final confirmed = await showConfirmDialog(
                    context,
                    title: 'Hide staff member?',
                    message:
                        '${staff.name} will be hidden from the admin '
                        'dashboard list. Their account and attendance '
                        'stay unaffected. You can unhide them anytime '
                        'from Hidden staff in the drawer.',
                    confirmLabel: 'Hide',
                    destructive: true,
                  );
                  if (!confirmed) {
                    return;
                  }
                  try {
                    await ref
                        .read(staffRepositoryProvider)
                        .setStaffHiddenByAdmin(
                          adminUid: admin.uid,
                          staffUid: staff.uid,
                          hidden: true,
                        );
                    ref.invalidate(adminDashboardProvider(admin.uid));
                    ref.invalidate(adminStaffListProvider(admin.uid));
                    navigator.pop();
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text('Staff hidden from dashboard.'),
                      ),
                    );
                  } catch (error) {
                    debugPrint('Could not hide staff: $error');
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Could not hide staff. Please try again.',
                        ),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.visibility_off_outlined, size: 19),
                label: const Text('Hide staff'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.danger,
                  side: BorderSide(
                    color: AppTheme.danger.withValues(alpha: 0.5),
                  ),
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({
    required this.icon,
    required this.label,
    required this.value,
    this.fitToLine = false,
  });

  final IconData icon;
  final String label;
  final String value;

  /// Shrinks the value to stay on one line instead of wrapping.
  final bool fitToLine;

  @override
  Widget build(BuildContext context) {
    final valueText = Text(
      value,
      textAlign: TextAlign.right,
      maxLines: fitToLine ? 1 : null,
      softWrap: !fitToLine,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: AppTheme.ink,
      ),
    );
    return Row(
      children: [
        Icon(icon, size: 19, color: AppTheme.muted),
        const SizedBox(width: 10),
        Expanded(
          flex: 4,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13.5, color: AppTheme.muted),
          ),
        ),
        Expanded(
          flex: 6,
          child: Align(
            alignment: Alignment.centerRight,
            child: fitToLine
                ? FittedBox(fit: BoxFit.scaleDown, child: valueText)
                : valueText,
          ),
        ),
      ],
    );
  }
}
