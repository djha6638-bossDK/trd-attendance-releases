import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/date_utils.dart';
import '../../data/models/staff.dart';
import '../../providers/firebase_providers.dart';
import '../../providers/reminder_providers.dart';
import '../../services/reminder_service.dart';

/// Attendance reminder settings: up to two daily reminder times (on/off and
/// time for each), plus the Android permission state needed for them to
/// actually appear. Opened from the home drawer.
class ReminderSettingsScreen extends ConsumerStatefulWidget {
  const ReminderSettingsScreen({required this.staff, super.key});

  final Staff staff;

  @override
  ConsumerState<ReminderSettingsScreen> createState() =>
      _ReminderSettingsScreenState();
}

class _ReminderSettingsScreenState
    extends ConsumerState<ReminderSettingsScreen> {
  bool _notificationsEnabled = true;
  bool _exactAllowed = true;

  Staff get staff => widget.staff;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadPermissionState());
  }

  Future<void> _loadPermissionState() async {
    final service = ref.read(reminderServiceProvider);
    final enabled = await service.notificationsEnabled();
    final exact = await service.canScheduleExact();
    if (!mounted) {
      return;
    }
    setState(() {
      _notificationsEnabled = enabled;
      _exactAllowed = exact;
    });
  }

  Future<void> _reschedule() async {
    await refreshReminders(
      service: ref.read(reminderServiceProvider),
      repository: ref.read(attendanceRepositoryProvider),
      staff: staff,
      settingsRepository: ref.read(appSettingsRepositoryProvider),
    );
  }

  Future<void> _requestNotifications() async {
    final granted = await ref
        .read(reminderServiceProvider)
        .requestNotificationPermission();
    if (!mounted) {
      return;
    }
    setState(() => _notificationsEnabled = granted);
    if (granted) {
      await _reschedule();
    }
  }

  Future<void> _saveSlot(int index, ReminderSlot slot) async {
    final service = ref.read(reminderServiceProvider);
    final current =
        ref.read(reminderSettingsProvider(staff.uid)).asData?.value ??
        ReminderSettings.defaults;
    final updated = index == 0
        ? current.copyWith(first: slot)
        : current.copyWith(second: slot);
    await service.saveSettings(staff.uid, updated);
    ref.invalidate(reminderSettingsProvider(staff.uid));
    if (slot.enabled && !_notificationsEnabled) {
      await _requestNotifications();
    }
    await _reschedule();
    await _loadPermissionState();
  }

  Future<void> _pickTime(int index, ReminderSlot slot) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: slot.hour, minute: slot.minute),
    );
    if (picked == null || !mounted) {
      return;
    }
    await _saveSlot(
      index,
      slot.copyWith(hour: picked.hour, minute: picked.minute),
    );
  }

  String _timeLabel(ReminderSlot slot) =>
      AppDate.timeLabel(DateTime(2000, 1, 1, slot.hour, slot.minute));

  @override
  Widget build(BuildContext context) {
    final settingsAsync = ref.watch(reminderSettingsProvider(staff.uid));
    final settings = settingsAsync.asData?.value ?? ReminderSettings.defaults;

    return Scaffold(
      appBar: AppBar(title: const Text('Attendance reminder')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: Column(
                  children: [
                    _ReminderRow(
                      label: 'Reminder 1',
                      slot: settings.first,
                      timeLabel: _timeLabel(settings.first),
                      onToggle: (value) =>
                          _saveSlot(0, settings.first.copyWith(enabled: value)),
                      onTapTime: () => _pickTime(0, settings.first),
                    ),
                    const Divider(height: 1),
                    _ReminderRow(
                      label: 'Reminder 2',
                      slot: settings.second,
                      timeLabel: _timeLabel(settings.second),
                      onToggle: (value) => _saveSlot(
                        1,
                        settings.second.copyWith(enabled: value),
                      ),
                      onTapTime: () => _pickTime(1, settings.second),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Reminders are sent only when attendance is not marked for '
              'that day. Tap a time to change it.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
            ),
            if (!_notificationsEnabled) ...[
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.notifications_off_outlined,
                        size: 20,
                        color: AppTheme.warning,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Notifications are off, so reminders will not '
                          'appear.',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: AppTheme.warning),
                        ),
                      ),
                      TextButton(
                        onPressed: _requestNotifications,
                        child: const Text('Enable'),
                      ),
                    ],
                  ),
                ),
              ),
            ] else if (!_exactAllowed) ...[
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.alarm_off_outlined,
                        size: 20,
                        color: AppTheme.warning,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Exact-time alarms are off; reminders may arrive '
                          'a few minutes late.',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: AppTheme.warning),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          await ref
                              .read(reminderServiceProvider)
                              .requestExactAlarmPermission();
                          await _loadPermissionState();
                          await _reschedule();
                        },
                        child: const Text('Allow'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReminderRow extends StatelessWidget {
  const _ReminderRow({
    required this.label,
    required this.slot,
    required this.timeLabel,
    required this.onToggle,
    required this.onTapTime,
  });

  final String label;
  final ReminderSlot slot;
  final String timeLabel;
  final ValueChanged<bool> onToggle;
  final VoidCallback onTapTime;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          const Icon(
            Icons.notifications_none_rounded,
            size: 20,
            color: AppTheme.muted,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
            ),
          ),
          InkWell(
            onTap: onTapTime,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Text(
                timeLabel,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: slot.enabled ? AppTheme.ink : AppTheme.muted,
                ),
              ),
            ),
          ),
          Switch(value: slot.enabled, onChanged: onToggle),
        ],
      ),
    );
  }
}
