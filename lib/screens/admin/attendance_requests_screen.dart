import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/date_utils.dart';
import '../../data/models/attendance_request.dart';
import '../../data/models/staff.dart';
import '../../providers/admin_providers.dart';
import '../../providers/attendance_providers.dart';
import '../../providers/firebase_providers.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/status_badge.dart';

/// Admin inbox for late attendance requests. Approve writes the real
/// attendance from the proposed data; reject only marks the request (the
/// staff member sees the rejection, with their name, on their bell).
class AttendanceRequestsScreen extends ConsumerWidget {
  const AttendanceRequestsScreen({required this.admin, super.key});

  final Staff admin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requestsAsync = ref.watch(pendingAttendanceRequestsProvider);
    final requests = requestsAsync.asData?.value ?? const <AttendanceRequest>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Attendance requests')),
      body: SafeArea(
        top: false,
        child: requestsAsync.isLoading && requestsAsync.asData == null
            ? const Center(child: CircularProgressIndicator())
            : requestsAsync.hasError && requestsAsync.asData == null
            ? Center(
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
                      Text(
                        'Could not load requests. Check your connection.',
                        textAlign: TextAlign.center,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
                      ),
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: () =>
                            ref.invalidate(pendingAttendanceRequestsProvider),
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
              )
            : requests.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        color: AppTheme.success,
                        size: 44,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No pending requests',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'New requests from staff will appear here.',
                        textAlign: TextAlign.center,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
                      ),
                    ],
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                children: [
                  for (final request in requests) ...[
                    _RequestCard(admin: admin, request: request),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
      ),
    );
  }
}

String _formatRange(String fromKey, String toKey) {
  final from = DateTime.tryParse(fromKey);
  final to = DateTime.tryParse(toKey);
  if (from == null || to == null) {
    return '$fromKey to $toKey';
  }
  if (AppDate.isSameDay(from, to)) {
    return AppDate.shortDate(from);
  }
  if (from.year == to.year) {
    final dayMonth = DateFormat('d MMM');
    return '${dayMonth.format(from)} to ${dayMonth.format(to)} ${to.year}';
  }
  return '${AppDate.shortDate(from)} to ${AppDate.shortDate(to)}';
}

class _RequestCard extends ConsumerWidget {
  const _RequestCard({required this.admin, required this.request});

  final Staff admin;
  final AttendanceRequest request;

  Future<void> _decide(
    BuildContext context,
    WidgetRef ref, {
    required bool approve,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final name = request.staffName;
    final dateLabel = AppDate.fullDate(
      DateTime.tryParse(request.date) ?? AppDate.todayIst(),
    );

    if (approve) {
      final confirmed = await showConfirmDialog(
        context,
        title: 'Approve attendance?',
        message:
            '$name\'s attendance for $dateLabel will be saved as '
            '${request.status.label}'
            '${request.station != null ? ' at ${request.station}' : ''}.',
        confirmLabel: 'Approve',
      );
      if (!confirmed) {
        return;
      }
    } else {
      final remark = await _askRejectReason(context);
      if (remark == null) {
        return;
      }
      try {
        await ref
            .read(attendanceRequestRepositoryProvider)
            .decide(
              request: request,
              admin: admin,
              approve: false,
              adminRemark: remark,
            );
        ref.invalidate(pendingAttendanceRequestsProvider);
        ref.invalidate(adminDashboardProvider(admin.uid));
        messenger.showSnackBar(
          const SnackBar(content: Text('Request rejected.')),
        );
      } catch (error) {
        debugPrint('Could not reject request: $error');
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not reject request. Please try again.'),
          ),
        );
      }
      return;
    }

    try {
      await ref
          .read(attendanceRequestRepositoryProvider)
          .decide(request: request, admin: admin, approve: true);
      ref.invalidate(pendingAttendanceRequestsProvider);
      ref.invalidate(adminDashboardProvider(admin.uid));
      messenger.showSnackBar(
        const SnackBar(content: Text('Request approved.')),
      );
    } catch (error) {
      debugPrint('Could not approve request: $error');
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not approve request. Please try again.'),
        ),
      );
    }
  }

  Future<String?> _askRejectReason(BuildContext context) async {
    final controller = TextEditingController();
    final result = await showDialog<String?>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded, color: AppTheme.danger),
        title: const Text('Reject request?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${request.staffName} will see that their attendance '
              'request was rejected.',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Reason (optional)',
                hintText: 'Write a note for the staff member',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final date = DateTime.tryParse(request.date);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 21,
                  backgroundColor: AppTheme.navy,
                  child: Text(
                    AppDate.initials(request.staffName),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        request.staffName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.ink,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${request.empId} • ${date == null ? request.date : AppDate.fullDate(date)}',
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
                const SizedBox(width: 8),
                StatusBadge(status: request.status),
              ],
            ),
            if (request.station != null) ...[
              const SizedBox(height: 12),
              _Line(
                icon: Icons.place_outlined,
                label: 'Duty location',
                value: request.station!,
              ),
            ],
            if (request.leaveFrom != null && request.leaveTo != null) ...[
              const SizedBox(height: 12),
              _Line(
                icon: Icons.date_range_outlined,
                label: 'Leave dates',
                value: _formatRange(request.leaveFrom!, request.leaveTo!),
                fitToLine: true,
              ),
            ],
            if (request.requestedAt != null) ...[
              const SizedBox(height: 12),
              _Line(
                icon: Icons.schedule_rounded,
                label: 'Requested at',
                value: AppDate.instantTimeLabel(request.requestedAt!),
              ),
            ],
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.background,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Reason',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.muted,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    request.reason,
                    style: const TextStyle(fontSize: 13.5, color: AppTheme.ink),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _decide(context, ref, approve: false),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: const Text('Reject'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.danger,
                      side: BorderSide(
                        color: AppTheme.danger.withValues(alpha: 0.5),
                      ),
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _decide(context, ref, approve: true),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Approve'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.success,
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.label,
    required this.value,
    this.fitToLine = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool fitToLine;

  @override
  Widget build(BuildContext context) {
    final valueText = Text(
      value,
      textAlign: TextAlign.right,
      maxLines: fitToLine ? 1 : null,
      softWrap: !fitToLine,
      style: const TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        color: AppTheme.ink,
      ),
    );
    return Row(
      children: [
        Icon(icon, size: 18, color: AppTheme.muted),
        const SizedBox(width: 10),
        Expanded(
          flex: 4,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: AppTheme.muted),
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
