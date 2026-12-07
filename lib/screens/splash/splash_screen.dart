import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/app_constants.dart';
import '../../core/date_utils.dart';
import '../../data/models/attendance_record.dart';
import '../../data/models/staff.dart';
import '../../providers/auth_providers.dart';
import '../../providers/firebase_providers.dart';
import '../../providers/reminder_providers.dart';
import '../../widgets/app_logo.dart';
import '../setup/setup_required_screen.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  bool _routed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _decideNextStep());
    ref.listenManual(authStateProvider, (_, _) => _decideNextStep());
    ref.listenManual(currentStaffProvider, (_, _) => _decideNextStep());
  }

  Future<void> _decideNextStep() async {
    if (!mounted || _routed) {
      return;
    }

    if (ref.read(firebaseInitErrorProvider) != null) {
      _routed = true;
      context.go('/setup');
      return;
    }

    final auth = ref.read(authStateProvider);
    if (auth.isLoading) {
      return;
    }
    if (auth.hasError) {
      return;
    }

    final user = auth.asData?.value;
    if (user == null) {
      _routed = true;
      context.go('/login');
      return;
    }

    final staff = ref.read(currentStaffProvider);
    if (staff.isLoading) {
      return;
    }
    if (staff.hasError) {
      return;
    }

    final staffValue = staff.asData?.value;
    if (staffValue == null || !staffValue.active) {
      _routed = true;
      context.go('/blocked');
      return;
    }

    if (staffValue.isAdmin) {
      _routed = true;
      context.go('/home');
      return;
    }

    // Every fresh app launch starts on the attendance sheet until today's
    // attendance has been saved. Skipping only affects the current launch, so
    // the next launch asks again.
    _routed = true;

    // First login after signup (and, for existing users, the first launch
    // after updating): ask once for the permissions reminders need.
    await _maybeShowPermissionPrompt(staffValue);
    if (!mounted) {
      return;
    }

    var needsAttendance = true;
    try {
      final record = await ref
          .read(attendanceRepositoryProvider)
          .getToday(staffValue.uid)
          .timeout(const Duration(seconds: 8));
      needsAttendance = record == null;

      // On the weekly rest day, attendance is marked Rest automatically so
      // staff never has to fill the sheet on their off day. Only an unmarked
      // today is touched; an existing entry is never overwritten.
      if (record == null && staffValue.isRestDay(AppDate.todayIst())) {
        try {
          await ref
              .read(attendanceRepositoryProvider)
              .saveToday(
                staff: staffValue,
                status: AttendanceStatus.rest,
                isNew: true,
                bypassCutoff: true,
              );
          needsAttendance = false;
        } catch (error) {
          debugPrint('Could not auto-mark rest day: $error');
        }
      }

      // If today's filling deadline (set by admin, cached locally) has
      // passed, land on home — it shows the closed state with the request
      // option — instead of pushing the filling sheet. The rest-day
      // auto-mark above still applies.
      if (record == null && needsAttendance) {
        try {
          final settings = await ref
              .read(appSettingsRepositoryProvider)
              .readCachedSettings();
          if (settings.isPastCutoff(AppDate.nowIst())) {
            needsAttendance = false;
          }
        } catch (_) {}
      }
    } catch (error) {
      // If the check fails, still land on the attendance sheet: it shows its
      // own retry / skip options instead of silently letting the day pass.
      debugPrint('Could not check today\'s attendance: $error');
    }

    if (!mounted) {
      return;
    }

    // Top up the on-device attendance reminders for the coming days. This
    // never blocks routing and failures are only logged.
    unawaited(
      refreshReminders(
        service: ref.read(reminderServiceProvider),
        repository: ref.read(attendanceRepositoryProvider),
        staff: staffValue,
        settingsRepository: ref.read(appSettingsRepositoryProvider),
      ),
    );
    context.go(needsAttendance ? '/attendance?mode=launch' : '/home');
  }

  /// One-time prompt on the first login after signup: asks for the
  /// notification permission and then the exact-alarm permission that
  /// reminders need, while the user is right there to decide. Shown at most
  /// once per user on this device, and skipped silently when notifications
  /// are unavailable (tests) or already allowed.
  Future<void> _maybeShowPermissionPrompt(Staff staff) async {
    final service = ref.read(reminderServiceProvider);
    if (!await service.isAvailable()) {
      return;
    }
    if (await service.permissionPromptShown(staff.uid)) {
      return;
    }
    if (await service.notificationsEnabled()) {
      await service.markPermissionPromptShown(staff.uid);
      return;
    }
    if (!mounted) {
      return;
    }

    final allow = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(
          Icons.notifications_active_outlined,
          color: AppTheme.navy,
        ),
        title: const Text('Allow attendance reminders'),
        content: const Text(
          'We can remind you at 9:30 AM and 11:30 AM if your attendance '
          'is not marked yet. No reminder is sent on your rest day or '
          'leave days.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Allow'),
          ),
        ],
      ),
    );
    await service.markPermissionPromptShown(staff.uid);
    if (allow != true || !mounted) {
      return;
    }
    await service.requestNotificationPermission();
    if (mounted && !await service.canScheduleExact()) {
      await service.requestExactAlarmPermission();
    }
  }

  void _retry() {
    setState(() => _routed = false);
    ref.invalidate(authStateProvider);
    ref.invalidate(currentStaffProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) => _decideNextStep());
  }

  @override
  Widget build(BuildContext context) {
    final initError = ref.watch(firebaseInitErrorProvider);
    if (initError != null) {
      return SetupRequiredScreen(error: initError);
    }

    final auth = ref.watch(authStateProvider);
    final staffState = ref.watch(currentStaffProvider);

    return Scaffold(
      // Fallback behind the gradient: even if the first frame is painted
      // before the window finishes sizing, the uncovered area stays dark
      // instead of showing the light scaffold background.
      backgroundColor: AppTheme.navy,
      body: Container(
        key: const Key('splash-background'),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppTheme.navy, Color(0xFF0E5A7A), Color(0xFF0F8B8D)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              children: [
                const Spacer(flex: 3),
                const AppLogo(size: 86),
                const SizedBox(height: 26),
                const Text(
                  AppConstants.appName,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  AppConstants.appTagline,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(flex: 4),
                if (auth.hasError || staffState.hasError)
                  _ConnectionError(onRetry: _retry)
                else
                  SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                const SizedBox(height: 20),
                Text(
                  'TRD Staff Attendance',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.45),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 14),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ConnectionError extends StatelessWidget {
  const _ConnectionError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          'Could not connect. Please check your internet.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.85),
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: onRetry,
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          child: const Text('Try again'),
        ),
      ],
    );
  }
}
