import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/app_constants.dart';
import '../../providers/auth_providers.dart';
import '../../providers/firebase_providers.dart';
import '../../providers/reminder_providers.dart';
import '../../widgets/primary_button.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final shouldSignOut = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Sign out?'),
        content: const Text(
          'You will need your employee ID and password to sign in again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );

    if (shouldSignOut != true || !context.mounted) {
      return;
    }

    // Reminders belong to this account; clear them before signing out so the
    // next user on this phone does not get the previous user's reminders.
    await ref.read(reminderServiceProvider).cancelAllReminders();
    // Forget remembered credentials: the next sign-in must be typed fresh.
    await ref.read(credentialsStoreProvider).clear();
    await ref.read(authRepositoryProvider).signOut();
    ref.invalidate(authStateProvider);
    ref.invalidate(currentStaffProvider);
    if (context.mounted) {
      context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staffAsync = ref.watch(currentStaffProvider);
    final staff = staffAsync.asData?.value;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: SafeArea(
        top: false,
        child: staff == null
            ? Center(
                child: staffAsync.hasError
                    ? Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.cloud_off_rounded,
                              color: AppTheme.muted,
                              size: 44,
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'Could not load your profile. Please check your connection.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            FilledButton(
                              onPressed: () =>
                                  ref.invalidate(currentStaffProvider),
                              child: const Text('Try again'),
                            ),
                          ],
                        ),
                      )
                    : const CircularProgressIndicator(),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                children: [
                  Center(
                    child: Column(
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [AppTheme.navy, AppTheme.teal],
                            ),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Text(
                            staff.initials,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          staff.name,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          staff.designation,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: AppTheme.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 3,
                      ),
                      child: Column(
                        children: [
                          _ProfileRow(
                            icon: Icons.badge_outlined,
                            label: 'Employee ID',
                            value: staff.empId,
                          ),
                          const Divider(height: 1),
                          _ProfileRow(
                            icon: Icons.phone_outlined,
                            label: 'Phone',
                            value: staff.phone.isEmpty
                                ? 'Not added'
                                : staff.phone,
                          ),
                          const Divider(height: 1),
                          _ProfileRow(
                            icon: Icons.verified_user_outlined,
                            label: 'Account',
                            value: staff.isAdmin ? 'Admin' : 'Staff',
                          ),
                          const Divider(height: 1),
                          _ProfileRow(
                            icon: Icons.bedtime_outlined,
                            label: 'Rest day',
                            value: staff.restDayLabel,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 3,
                      ),
                      child: Column(
                        children: [
                          const _ProfileRow(
                            icon: Icons.info_outline_rounded,
                            label: 'App',
                            value: AppConstants.appName,
                          ),
                          const Divider(height: 1),
                          _ProfileRow(
                            icon: Icons.numbers_rounded,
                            label: 'Version',
                            value: AppConstants.appVersion,
                          ),
                          const Divider(height: 1),
                          _ProfileRow(
                            icon: Icons.person_outline_rounded,
                            label: 'Made by',
                            value: AppConstants.developerName,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  PrimaryButton(
                    label: 'Sign out',
                    icon: Icons.logout_rounded,
                    onPressed: () => _confirmSignOut(context, ref),
                    backgroundColor: AppTheme.danger,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'For account changes, contact your office in-charge.',
                    textAlign: TextAlign.center,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
                  ),
                ],
              ),
      ),
    );
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({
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
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppTheme.muted),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppTheme.ink,
            ),
          ),
        ],
      ),
    );
  }
}
