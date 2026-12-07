import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/date_utils.dart';
import '../providers/sync_providers.dart';

/// Runs cache maintenance when the app resumes and at IST midnight.
///
/// Keeping this outside the screens means the date rollover also works while
/// the home screen stays open overnight.
class AppLifecycleScope extends ConsumerStatefulWidget {
  const AppLifecycleScope({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLifecycleScope> createState() => _AppLifecycleScopeState();
}

class _AppLifecycleScopeState extends ConsumerState<AppLifecycleScope>
    with WidgetsBindingObserver {
  Timer? _midnightTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnightTick();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnightTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      return;
    }

    _scheduleMidnightTick();
    unawaited(ref.read(syncControllerProvider).onAppResume());
  }

  void _scheduleMidnightTick() {
    _midnightTimer?.cancel();

    final now = AppDate.nowIst();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    final delay = nextMidnight.difference(now) + const Duration(seconds: 2);

    _midnightTimer = Timer(delay, () {
      _scheduleMidnightTick();
      unawaited(ref.read(syncControllerProvider).onAppResume());
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
