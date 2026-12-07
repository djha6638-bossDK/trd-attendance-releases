import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/app_constants.dart';
import '../../core/date_utils.dart';
import '../../data/models/attendance_record.dart';
import '../../data/models/staff.dart';
import '../../data/models/staff_today_status.dart';
import '../../providers/admin_providers.dart';
import '../../providers/firebase_providers.dart';
import '../../providers/update_providers.dart';
import '../../widgets/app_info_dialog.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/drawer_tile.dart';
import '../../widgets/status_badge.dart';
import '../../widgets/update_card.dart';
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

  Staff get staff => widget.staff;

  Future<void> _refresh() async {
    ref.invalidate(adminStaffListProvider(staff.uid));
    ref.invalidate(adminTodayAttendanceProvider(AppDate.todayKey()));
    ref.invalidate(updateCheckProvider);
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
          DrawerTile(
            icon: Icons.visibility_off_outlined,
            title: 'Hidden staff',
            subtitle: hiddenCount == 0 ? 'None hidden' : '$hiddenCount hidden',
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

  @override
  Widget build(BuildContext context) {
    final dashboardAsync = ref.watch(adminDashboardProvider(staff.uid));
    final data = dashboardAsync.asData?.value;
    final visible = data?.visible ?? const <StaffTodayStatus>[];

    final query = _query.trim().toLowerCase();
    final filtered = query.isEmpty
        ? visible
        : visible
              .where(
                (row) =>
                    row.staff.name.toLowerCase().contains(query) ||
                    row.staff.empId.toLowerCase().contains(query) ||
                    row.staff.designation.toLowerCase().contains(query),
              )
              .toList();

    // Same in-app update offer as the staff home — admins update too.
    final updateInfo = ref.watch(updateCheckProvider).asData?.value;

    final marked = visible.where((row) => row.isMarked).length;
    final onDuty = visible.where((row) => row.isOnDuty).length;
    final rest = visible.where((row) => row.isRest).length;
    final leave = visible.where((row) => row.isLeave).length;

    return Scaffold(
      drawer: _buildAdminDrawer(context, data),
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
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              if (updateInfo != null) ...[
                UpdateCard(info: updateInfo),
                const SizedBox(height: 16),
              ],
              Row(
                children: [
                  const Icon(
                    Icons.calendar_today_rounded,
                    size: 16,
                    color: AppTheme.muted,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppDate.fullDate(AppDate.todayIst()),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
              const SizedBox(height: 18),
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
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            _SummaryStat(
                              value: '${visible.length}',
                              label: 'Total staff',
                            ),
                            _SummaryStat(
                              value: '$marked',
                              label: 'Marked',
                              valueColor: AppTheme.success,
                            ),
                            _SummaryStat(
                              value: '${visible.length - marked}',
                              label: 'Not marked',
                              valueColor: AppTheme.warning,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Divider(height: 1),
                        const SizedBox(height: 10),
                        Text(
                          'On duty $onDuty • Rest $rest • Leave $leave',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppTheme.muted),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  onChanged: (value) => setState(() => _query = value),
                  decoration: const InputDecoration(
                    hintText: 'Search name or employee ID',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
                const SizedBox(height: 16),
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

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.value,
    required this.label,
    this.valueColor,
  });

  final String value;
  final String label;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: valueColor ?? AppTheme.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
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
    final station = row.station;
    final (avatarBg, avatarFg) = switch (row.today?.status) {
      AttendanceStatus.onDuty => (AppTheme.successBackground, AppTheme.success),
      AttendanceStatus.rest => (AppTheme.restBackground, AppTheme.rest),
      AttendanceStatus.leave => (AppTheme.leaveBackground, AppTheme.leave),
      null => (AppTheme.warningBackground, AppTheme.warning),
    };

    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 23,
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
                    Text(
                      staff.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.ink,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${staff.designation} • ${staff.empId}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.muted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (station != null) ...[
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(
                            Icons.place_outlined,
                            size: 13,
                            color: AppTheme.muted,
                          ),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              station,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.muted,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (!staff.active)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.background,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppTheme.line),
                  ),
                  child: const Text(
                    'Inactive',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.muted,
                    ),
                  ),
                )
              else
                StatusBadge(status: row.today?.status),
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
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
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
    );
  }
}
