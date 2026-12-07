import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/date_utils.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/staff.dart';
import '../../providers/firebase_providers.dart';
import '../../providers/settings_providers.dart';

/// Admin setting: a daily deadline until which staff can fill their own
/// attendance. After the deadline they can only send a request for admin
/// approval. Stored globally in `appSettings/main` (all staff).
class AttendanceDeadlineScreen extends ConsumerStatefulWidget {
  const AttendanceDeadlineScreen({required this.admin, super.key});

  final Staff admin;

  @override
  ConsumerState<AttendanceDeadlineScreen> createState() =>
      _AttendanceDeadlineScreenState();
}

class _AttendanceDeadlineScreenState
    extends ConsumerState<AttendanceDeadlineScreen> {
  bool _loaded = false;
  bool _enabled = false;
  int _minutes = 720;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    AppSettings settings;
    try {
      settings = await ref
          .read(appSettingsRepositoryProvider)
          .getSettingsFreshOrCache();
    } catch (_) {
      settings = AppSettings.defaults;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _enabled = settings.cutoffEnabled;
      _minutes = settings.cutoffMinutes;
      _loaded = true;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(appSettingsRepositoryProvider)
          .saveSettings(
            AppSettings(cutoffEnabled: _enabled, cutoffMinutes: _minutes),
          );
      ref.invalidate(appSettingsProvider);
      messenger.showSnackBar(
        const SnackBar(content: Text('Deadline updated.')),
      );
    } catch (error) {
      debugPrint('Could not save attendance deadline: $error');
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not save deadline. Please try again.'),
          ),
        );
        AppSettings cached;
        try {
          cached = await ref
              .read(appSettingsRepositoryProvider)
              .readCachedSettings();
        } catch (_) {
          cached = AppSettings.defaults;
        }
        if (mounted) {
          setState(() {
            _enabled = cached.cutoffEnabled;
            _minutes = cached.cutoffMinutes;
          });
        }
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _minutes ~/ 60, minute: _minutes % 60),
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() => _minutes = picked.hour * 60 + picked.minute);
    await _save();
  }

  String get _timeLabel =>
      AppDate.timeLabel(DateTime(2000, 1, 1, _minutes ~/ 60, _minutes % 60));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Attendance deadline')),
      body: SafeArea(
        top: false,
        child: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                children: [
                  Card(
                    child: Column(
                      children: [
                        SwitchListTile(
                          title: const Text('Deadline on'),
                          subtitle: const Text(
                            'Staff can fill attendance only until the '
                            'set time.',
                          ),
                          value: _enabled,
                          onChanged: _saving
                              ? null
                              : (value) async {
                                  setState(() => _enabled = value);
                                  await _save();
                                },
                        ),
                        if (_enabled) ...[
                          const Divider(height: 1, indent: 16, endIndent: 16),
                          ListTile(
                            leading: const Icon(
                              Icons.schedule_rounded,
                              color: AppTheme.muted,
                            ),
                            title: const Text('Deadline time'),
                            trailing: Text(
                              _timeLabel,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ink,
                              ),
                            ),
                            onTap: _saving ? null : _pickTime,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Applies to all staff, every day (IST). After this '
                    'time, staff can only send a request — attendance is '
                    'saved only after admin approval.',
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
