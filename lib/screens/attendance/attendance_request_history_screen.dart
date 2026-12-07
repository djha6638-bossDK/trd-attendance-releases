import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/date_utils.dart';
import '../../data/models/attendance_request.dart';
import '../../data/models/staff.dart';
import '../../providers/attendance_providers.dart';
import '../../providers/firebase_providers.dart';

/// The staff member's own attendance requests and their outcomes. Opening
/// this screen marks rejected requests as seen, so the home bell goes
/// back to its normal colour afterwards.
class AttendanceRequestHistoryScreen extends ConsumerStatefulWidget {
  const AttendanceRequestHistoryScreen({required this.staff, super.key});

  final Staff staff;

  @override
  ConsumerState<AttendanceRequestHistoryScreen> createState() =>
      _AttendanceRequestHistoryScreenState();
}

class _AttendanceRequestHistoryScreenState
    extends ConsumerState<AttendanceRequestHistoryScreen> {
  bool _markedSeen = false;

  Staff get staff => widget.staff;

  Future<void> _markSeen(List<AttendanceRequest> requests) async {
    await ref
        .read(attendanceRequestRepositoryProvider)
        .markRequestsSeen(staff.uid, requests.map((request) => request.id));
    ref.invalidate(unseenRejectedRequestsProvider(staff.uid));
  }

  @override
  Widget build(BuildContext context) {
    final requestsAsync = ref.watch(myAttendanceRequestsProvider(staff.uid));
    final requests = requestsAsync.asData?.value ?? const <AttendanceRequest>[];

    if (requests.isNotEmpty && !_markedSeen) {
      _markedSeen = true;
      final snapshot = List<AttendanceRequest>.of(requests);
      WidgetsBinding.instance.addPostFrameCallback((_) => _markSeen(snapshot));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('My requests')),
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
                        'Could not load your requests. Check your connection.',
                        textAlign: TextAlign.center,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
                      ),
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: () => ref.invalidate(
                          myAttendanceRequestsProvider(staff.uid),
                        ),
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
                        Icons.fact_check_outlined,
                        color: AppTheme.muted,
                        size: 44,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No requests yet',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Requests you send after the daily deadline will '
                        'appear here.',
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
                    _RequestHistoryCard(request: request),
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

class _RequestHistoryCard extends StatelessWidget {
  const _RequestHistoryCard({required this.request});

  final AttendanceRequest request;

  @override
  Widget build(BuildContext context) {
    final date = DateTime.tryParse(request.date);
    final proposed = StringBuffer(request.status.label);
    if (request.station != null) {
      proposed.write(' • ${request.station}');
    } else if (request.leaveFrom != null && request.leaveTo != null) {
      proposed.write(
        ' • ${_formatRange(request.leaveFrom!, request.leaveTo!)}',
      );
    }

    final (chipBg, chipFg, chipLabel) = switch (request.state) {
      AttendanceRequestState.pending => (
        AppTheme.warningBackground,
        AppTheme.warning,
        'Pending',
      ),
      AttendanceRequestState.approved => (
        AppTheme.successBackground,
        AppTheme.success,
        'Approved',
      ),
      AttendanceRequestState.rejected => (
        AppTheme.dangerBackground,
        AppTheme.danger,
        'Rejected',
      ),
    };

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    date == null ? request.date : AppDate.fullDate(date),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.ink,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: chipBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: chipFg.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    chipLabel,
                    style: TextStyle(
                      color: chipFg,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              proposed.toString(),
              style: const TextStyle(fontSize: 13, color: AppTheme.muted),
            ),
            const SizedBox(height: 10),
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
            if (request.state != AttendanceRequestState.pending) ...[
              const SizedBox(height: 10),
              Text(
                request.decidedByName == null
                    ? chipLabel
                    : '${request.state == AttendanceRequestState.approved ? 'Approved' : 'Rejected'} by ${request.decidedByName}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: chipFg,
                ),
              ),
              if (request.adminRemark != null) ...[
                const SizedBox(height: 4),
                Text(
                  '"${request.adminRemark}"',
                  style: const TextStyle(
                    fontSize: 13,
                    fontStyle: FontStyle.italic,
                    color: AppTheme.muted,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
