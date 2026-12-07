import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models/staff.dart';
import '../../providers/admin_providers.dart';
import '../../providers/firebase_providers.dart';
import '../../widgets/confirm_dialog.dart';

/// Staff the admin hid from the dashboard, with unhide actions. Opened from
/// the admin drawer.
class HiddenStaffScreen extends ConsumerWidget {
  const HiddenStaffScreen({required this.admin, super.key});

  final Staff admin;

  Future<void> _unhide(BuildContext context, WidgetRef ref, Staff staff) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showConfirmDialog(
      context,
      title: 'Unhide staff member?',
      message:
          '${staff.name} will become visible on the admin dashboard again.',
      confirmLabel: 'Unhide',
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
            hidden: false,
          );
      ref.invalidate(adminDashboardProvider(admin.uid));
      ref.invalidate(adminStaffListProvider(admin.uid));
      messenger.showSnackBar(
        SnackBar(content: Text('${staff.name} is visible again.')),
      );
    } catch (error) {
      debugPrint('Could not unhide staff: $error');
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not unhide staff. Please try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboardAsync = ref.watch(adminDashboardProvider(admin.uid));
    final hidden = dashboardAsync.asData?.value.hidden ?? const <Staff>[];

    return Scaffold(
      appBar: AppBar(title: const Text('Hidden staff')),
      body: SafeArea(
        top: false,
        child: dashboardAsync.isLoading && dashboardAsync.asData == null
            ? const Center(child: CircularProgressIndicator())
            : dashboardAsync.hasError && dashboardAsync.asData == null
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
                        'Could not load hidden staff. Check your connection.',
                        textAlign: TextAlign.center,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
                      ),
                      const SizedBox(height: 18),
                      FilledButton(
                        onPressed: () {
                          ref.invalidate(adminDashboardProvider(admin.uid));
                          ref.invalidate(adminStaffListProvider(admin.uid));
                        },
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
              )
            : hidden.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.visibility_off_outlined,
                        color: AppTheme.muted,
                        size: 44,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No hidden staff',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Staff you hide from the dashboard will appear '
                        'here. You can unhide them anytime.',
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
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                children: [
                  for (final staff in hidden) ...[
                    Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 21,
                              backgroundColor: AppTheme.background,
                              child: Text(
                                staff.initials,
                                style: const TextStyle(
                                  color: AppTheme.muted,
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
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonal(
                              onPressed: () => _unhide(context, ref, staff),
                              // The theme's button minimum width is
                              // infinite (full-width buttons in columns);
                              // inside a Row that breaks layout, so this
                              // button gets an explicit bounded size.
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(88, 40),
                              ),
                              child: const Text('Unhide'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
      ),
    );
  }
}
