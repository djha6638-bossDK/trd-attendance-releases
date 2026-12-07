import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/date_utils.dart';
import '../../data/models/attendance_record.dart';
import '../../data/models/staff.dart';
import '../../data/repositories/attendance_repository.dart';
import '../../providers/attendance_providers.dart';
import '../../providers/auth_providers.dart';
import '../../providers/firebase_providers.dart';
import '../../providers/reminder_providers.dart';
import '../../providers/settings_providers.dart';
import '../../widgets/primary_button.dart';

class AttendanceSheetScreen extends ConsumerWidget {
  const AttendanceSheetScreen({
    super.key,
    this.launchGate = false,
    this.requestMode = false,
  });

  /// When true the sheet was opened automatically at app launch. It hides the
  /// back button and offers "Skip for now" so the user can go to the home
  /// screen without saving (the sheet will appear again on the next launch).
  final bool launchGate;

  /// When true this is the late-attendance request form (dim styling):
  /// the same duty fields plus a required reason, submitted for admin
  /// approval instead of saving attendance directly.
  final bool requestMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staffAsync = ref.watch(currentStaffProvider);

    if (staffAsync.isLoading) {
      return _SheetScaffold(
        launchGate: launchGate,
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    if (staffAsync.hasError) {
      return _SheetScaffold(
        launchGate: launchGate,
        child: _LoadError(onRetry: () => ref.invalidate(currentStaffProvider)),
      );
    }

    final staff = staffAsync.asData?.value;
    if (staff == null) {
      return _SheetScaffold(
        launchGate: launchGate,
        child: _LoadError(
          message:
              'Your staff profile could not be loaded. Please sign in again.',
          onRetry: () {
            ref.invalidate(currentStaffProvider);
            context.go('/');
          },
        ),
      );
    }

    final recordAsync = ref.watch(todayAttendanceOnceProvider(staff.uid));

    if (recordAsync.isLoading) {
      return _SheetScaffold(
        launchGate: launchGate,
        onSkip: launchGate ? () => context.go('/home') : null,
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    if (recordAsync.hasError) {
      return _SheetScaffold(
        launchGate: launchGate,
        child: _LoadError(
          onRetry: () => ref.invalidate(todayAttendanceOnceProvider(staff.uid)),
          onSkip: launchGate ? () => context.go('/home') : null,
        ),
      );
    }

    return _AttendanceForm(
      staff: staff,
      initialRecord: recordAsync.asData?.value,
      launchGate: launchGate,
      requestMode: requestMode,
    );
  }
}

class _SheetScaffold extends StatelessWidget {
  const _SheetScaffold({
    required this.child,
    this.launchGate = false,
    this.onSkip,
  });

  final Widget child;
  final bool launchGate;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !launchGate,
        title: const Text("Today's attendance"),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: child),
            if (onSkip != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: TextButton(
                  onPressed: onSkip,
                  child: const Text('Skip for now'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.onRetry, this.message, this.onSkip});

  final VoidCallback onRetry;
  final String? message;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    return Center(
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
              message ??
                  'Could not load today\'s attendance. Check your connection.',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
            ),
            const SizedBox(height: 18),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
            if (onSkip != null) ...[
              const SizedBox(height: 6),
              TextButton(onPressed: onSkip, child: const Text('Skip for now')),
            ],
          ],
        ),
      ),
    );
  }
}

class _AttendanceForm extends ConsumerStatefulWidget {
  const _AttendanceForm({
    required this.staff,
    required this.initialRecord,
    this.launchGate = false,
    this.requestMode = false,
  });

  final Staff staff;
  final AttendanceRecord? initialRecord;
  final bool launchGate;
  final bool requestMode;

  @override
  ConsumerState<_AttendanceForm> createState() => _AttendanceFormState();
}

class _AttendanceFormState extends ConsumerState<_AttendanceForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _stationController;
  late final TextEditingController _reasonController;
  late AttendanceStatus _status;
  late DateTime _leaveFrom;
  late DateTime _leaveTo;

  bool _saving = false;
  String? _error;

  bool get _isUpdate => widget.initialRecord != null;

  /// Whether the current form selection would create or change today's
  /// attendance (always true except for a future-only leave range).
  bool get _wouldTouchToday {
    if (_isUpdate) {
      return true;
    }
    if (_status == AttendanceStatus.leave) {
      final today = AppDate.todayIst();
      return !_leaveFrom.isAfter(today) && !_leaveTo.isBefore(today);
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    _status =
        widget.initialRecord?.status ??
        (widget.staff.isRestDay(AppDate.todayIst())
            ? AttendanceStatus.rest
            : AttendanceStatus.onDuty);
    _stationController = TextEditingController(
      text: widget.initialRecord?.station ?? '',
    );
    _reasonController = TextEditingController();
    final today = AppDate.todayIst();
    _leaveFrom = today;
    _leaveTo = today;
  }

  @override
  void dispose() {
    _stationController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  void _selectStatus(AttendanceStatus status) {
    if (_status == status) {
      return;
    }
    setState(() {
      _status = status;
      _error = null;
    });
  }

  /// Number of days in the selected leave range, inclusive. Computed on UTC
  /// midnights so daylight-saving changes cannot shift the count.
  int get _leaveDays {
    final from = DateTime.utc(
      _leaveFrom.year,
      _leaveFrom.month,
      _leaveFrom.day,
    );
    final to = DateTime.utc(_leaveTo.year, _leaveTo.month, _leaveTo.day);
    return to.difference(from).inDays + 1;
  }

  Future<void> _pickLeaveFrom() async {
    if (_saving) {
      return;
    }
    final today = AppDate.todayIst();
    final picked = await showDatePicker(
      context: context,
      initialDate: _leaveFrom.isBefore(today) ? today : _leaveFrom,
      firstDate: today,
      lastDate: DateTime(today.year + 1, today.month, today.day),
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      _leaveFrom = picked;
      if (_leaveTo.isBefore(picked)) {
        _leaveTo = picked;
      }
      _error = null;
    });
  }

  Future<void> _pickLeaveTo() async {
    if (_saving) {
      return;
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: _leaveTo.isBefore(_leaveFrom) ? _leaveFrom : _leaveTo,
      firstDate: _leaveFrom,
      lastDate: DateTime(_leaveFrom.year + 1, _leaveFrom.month, _leaveFrom.day),
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      _leaveTo = picked;
      _error = null;
    });
  }

  Future<void> _sendRequest(String reason) async {
    setState(() => _saving = true);
    try {
      await ref
          .read(attendanceRequestRepositoryProvider)
          .createMine(
            staff: widget.staff,
            dateKey: AppDate.todayKey(),
            status: _status,
            station: _status == AttendanceStatus.onDuty
                ? _stationController.text
                : null,
            leaveFrom: _status == AttendanceStatus.leave
                ? AppDate.key(_leaveFrom)
                : null,
            leaveTo: _status == AttendanceStatus.leave
                ? AppDate.key(_leaveTo)
                : null,
            reason: reason,
          );
      if (mounted) {
        context.pop(true);
      }
    } catch (error) {
      debugPrint('Attendance request failed: $error');
      if (mounted) {
        setState(
          () => _error =
              'Could not send the request. Please check your connection and try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _error = null);

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    if (_status == AttendanceStatus.leave) {
      if (_leaveDays < 1) {
        setState(
          () => _error = 'Leave end date must be on or after the start date.',
        );
        return;
      }
      if (_leaveDays > AttendanceRepository.maxLeaveDays) {
        setState(
          () => _error =
              'Leave can be applied for up to '
              '${AttendanceRepository.maxLeaveDays} days at a time.',
        );
        return;
      }
    }

    if (widget.requestMode) {
      final reason = _reasonController.text.trim();
      if (reason.length < 3) {
        setState(() => _error = 'Please write a reason for the request.');
        return;
      }
      await _sendRequest(reason);
      return;
    }

    final appSettings = ref.read(appSettingsProvider).asData?.value;
    if (appSettings != null &&
        appSettings.isPastCutoff(AppDate.nowIst()) &&
        _wouldTouchToday) {
      setState(
        () => _error =
            'Filling time has ended for today. '
            'Please send a request instead.',
      );
      return;
    }

    setState(() => _saving = true);

    try {
      final repository = ref.read(attendanceRepositoryProvider);
      if (_status == AttendanceStatus.leave) {
        await repository.saveLeaveRange(
          staff: widget.staff,
          from: _leaveFrom,
          to: _leaveTo,
        );
      } else {
        await repository.saveToday(
          staff: widget.staff,
          status: _status,
          isNew: !_isUpdate,
          station: _status == AttendanceStatus.onDuty
              ? _stationController.text
              : null,
        );
      }

      if (mounted) {
        // Attendance for today now exists, so any reminder still scheduled
        // for today must not fire.
        await ref
            .read(reminderServiceProvider)
            .cancelRemindersForDate(AppDate.todayIst());
        if (_status == AttendanceStatus.leave) {
          // Rebuild upcoming reminders right away so the leave dates just
          // saved are skipped immediately, not only after the next launch.
          unawaited(
            refreshReminders(
              service: ref.read(reminderServiceProvider),
              repository: repository,
              staff: widget.staff,
              settingsRepository: ref.read(appSettingsRepositoryProvider),
            ),
          );
        }
      }
      if (!mounted) {
        return;
      }
      if (widget.launchGate) {
        final messenger = ScaffoldMessenger.of(context);
        context.go('/home');
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              _status == AttendanceStatus.leave
                  ? 'Leave saved.'
                  : 'Attendance saved.',
            ),
          ),
        );
      } else {
        context.pop(true);
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is AttendanceCutoffException
              ? 'Filling time has ended for today. '
                    'Please send a request instead.'
              : error is ArgumentError
              ? '${error.message ?? 'Please check the details and try again.'}'
              : 'Could not save attendance. Please check your connection and try again.',
        );
      }
      debugPrint('Attendance save failed: $error');
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final appSettings = ref.watch(appSettingsProvider).asData?.value;
    final closedNow =
        !widget.requestMode &&
        appSettings != null &&
        appSettings.isPastCutoff(AppDate.nowIst()) &&
        _wouldTouchToday;

    if (closedNow) {
      return Scaffold(
        appBar: AppBar(title: const Text("Today's attendance")),
        body: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.schedule_rounded,
                  size: 48,
                  color: AppTheme.muted,
                ),
                const SizedBox(height: 16),
                Text(
                  'Filling time ended',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'Today\'s attendance could be filled only until '
                  '${appSettings.cutoffLabel}. Send a request and the '
                  'admin can approve it for you.',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: () =>
                      context.pushReplacement('/attendance?mode=request'),
                  icon: const Icon(Icons.send_rounded, size: 19),
                  label: const Text('Request for attendance'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: widget.requestMode ? const Color(0xFFE7ECF2) : null,
      appBar: AppBar(
        backgroundColor: widget.requestMode ? const Color(0xFFE7ECF2) : null,
        automaticallyImplyLeading: !widget.launchGate,
        titleSpacing: widget.launchGate ? 20 : 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.requestMode
                  ? 'Request for attendance'
                  : "Today's attendance",
            ),
            const SizedBox(height: 2),
            Text(
              AppDate.fullDate(AppDate.todayIst()),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppTheme.muted,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + keyboardInset),
            children: [
              if (widget.requestMode) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.line),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: AppTheme.muted,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Filling time has ended for today. Fill the '
                          'details and send a request — attendance will '
                          'be saved only after admin approval.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppTheme.muted, height: 1.5),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Text(
                'Duty status',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _DutyOption(
                        selected: _status == AttendanceStatus.onDuty,
                        title: 'On duty',
                        subtitle: 'I am working today',
                        icon: Icons.engineering_outlined,
                        accent: widget.requestMode
                            ? AppTheme.muted
                            : AppTheme.success,
                        background: widget.requestMode
                            ? AppTheme.restBackground
                            : AppTheme.successBackground,
                        onTap: _saving
                            ? null
                            : () => _selectStatus(AttendanceStatus.onDuty),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _DutyOption(
                        selected: _status == AttendanceStatus.rest,
                        title: 'Rest',
                        subtitle: 'Weekly rest',
                        icon: Icons.weekend_outlined,
                        accent: AppTheme.rest,
                        background: AppTheme.restBackground,
                        onTap: _saving
                            ? null
                            : () => _selectStatus(AttendanceStatus.rest),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _DutyOption(
                        selected: _status == AttendanceStatus.leave,
                        title: 'Leave',
                        subtitle: 'Apply leave',
                        icon: Icons.event_note_outlined,
                        accent: widget.requestMode
                            ? AppTheme.muted
                            : AppTheme.leave,
                        background: widget.requestMode
                            ? AppTheme.restBackground
                            : AppTheme.leaveBackground,
                        onTap: _saving
                            ? null
                            : () => _selectStatus(AttendanceStatus.leave),
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                child: switch (_status) {
                  AttendanceStatus.onDuty => Padding(
                    key: const ValueKey('station-field'),
                    padding: const EdgeInsets.only(top: 16),
                    child: TextFormField(
                      controller: _stationController,
                      enabled: !_saving,
                      maxLength: 80,
                      buildCounter:
                          (
                            _, {
                            required currentLength,
                            required isFocused,
                            maxLength,
                          }) => null,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        labelText: 'Working station',
                        hintText: 'e.g. Main gate, Block B',
                        prefixIcon: Icon(Icons.place_outlined),
                        helperText:
                            'Type the place where you are working today.',
                        helperMaxLines: 2,
                      ),
                      validator: (value) {
                        if (_status != AttendanceStatus.onDuty) {
                          return null;
                        }
                        if (value == null || value.trim().isEmpty) {
                          return 'Enter your working station';
                        }
                        return null;
                      },
                      onFieldSubmitted: (_) => _save(),
                    ),
                  ),
                  AttendanceStatus.leave => Padding(
                    key: const ValueKey('leave-fields'),
                    padding: const EdgeInsets.only(top: 16),
                    child: _LeaveRangeFields(
                      from: _leaveFrom,
                      to: _leaveTo,
                      days: _leaveDays,
                      enabled: !_saving,
                      onFromTap: _pickLeaveFrom,
                      onToTap: _pickLeaveTo,
                    ),
                  ),
                  AttendanceStatus.rest => const SizedBox.shrink(
                    key: ValueKey('rest-empty'),
                  ),
                },
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.line),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: AppTheme.muted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'You can update today\'s entry until midnight. '
                        'Leave can be applied from today onwards, up to '
                        '${AttendanceRepository.maxLeaveDays} days at a time. '
                        'Past dates are corrected by the office.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppTheme.muted,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                _ErrorBanner(message: _error!),
              ],
              if (widget.requestMode) ...[
                const SizedBox(height: 16),
                TextFormField(
                  controller: _reasonController,
                  enabled: !_saving,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Reason',
                    hintText: 'Why could you not mark attendance on time?',
                    prefixIcon: Icon(Icons.edit_note_outlined),
                  ),
                  validator: (value) {
                    if ((value ?? '').trim().length < 3) {
                      return 'Please write a reason for the request';
                    }
                    return null;
                  },
                ),
              ],
              const SizedBox(height: 18),
              PrimaryButton(
                label: widget.requestMode
                    ? 'Send request'
                    : _isUpdate
                    ? 'Update attendance'
                    : 'Save attendance',
                onPressed: _save,
                loading: _saving,
                icon: widget.requestMode
                    ? Icons.send_rounded
                    : Icons.check_rounded,
                backgroundColor: widget.requestMode
                    ? const Color(0xFF64748B)
                    : null,
              ),
              if (widget.launchGate) ...[
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: _saving ? null : () => context.go('/home'),
                  child: const Text('Skip for now'),
                ),
                const SizedBox(height: 10),
                Text(
                  'You can mark attendance later from the home screen.',
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LeaveRangeFields extends StatelessWidget {
  const _LeaveRangeFields({
    required this.from,
    required this.to,
    required this.days,
    required this.enabled,
    required this.onFromTap,
    required this.onToTap,
  });

  final DateTime from;
  final DateTime to;
  final int days;
  final bool enabled;
  final VoidCallback onFromTap;
  final VoidCallback onToTap;

  @override
  Widget build(BuildContext context) {
    final tooLong = days > AttendanceRepository.maxLeaveDays;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _LeaveDateField(
                label: 'Leave from',
                date: from,
                onTap: enabled ? onFromTap : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _LeaveDateField(
                label: 'Leave to',
                date: to,
                onTap: enabled ? onToTap : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          tooLong
              ? '$days days selected • Maximum '
                    '${AttendanceRepository.maxLeaveDays} days at a time'
              : days == 1
              ? '1 day of leave'
              : '$days days of leave',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: tooLong ? AppTheme.danger : AppTheme.muted,
          ),
        ),
      ],
    );
  }
}

class _LeaveDateField extends StatelessWidget {
  const _LeaveDateField({
    required this.label,
    required this.date,
    required this.onTap,
  });

  final String label;
  final DateTime date;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.calendar_month_outlined),
        ),
        child: Text(
          AppDate.shortDate(date),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 15, color: AppTheme.ink),
        ),
      ),
    );
  }
}

class _DutyOption extends StatelessWidget {
  const _DutyOption({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.background,
    required this.onTap,
  });

  final bool selected;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final Color background;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? background : AppTheme.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? accent : AppTheme.line,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: selected ? AppTheme.white : AppTheme.background,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, size: 20, color: accent),
                  ),
                  const Spacer(),
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 20,
                    color: selected ? accent : AppTheme.muted,
                  ),
                ],
              ),
              const Spacer(),
              const SizedBox(height: 12),
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: selected ? accent : AppTheme.ink,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11.5,
                  height: 1.35,
                  color: AppTheme.muted,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.dangerBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.danger.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppTheme.danger,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppTheme.danger,
                fontSize: 13,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
