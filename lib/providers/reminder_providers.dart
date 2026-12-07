import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/date_utils.dart';
import '../data/models/attendance_record.dart';
import '../data/models/staff.dart';
import '../data/models/app_settings.dart';
import '../data/repositories/app_settings_repository.dart';
import '../data/repositories/attendance_repository.dart';
import '../services/reminder_service.dart';
import 'cache_providers.dart';

final reminderServiceProvider = Provider<ReminderService>(
  (ref) => ReminderService(ref.watch(keyValueStoreProvider)),
);

/// One staff member's reminder times (defaults applied when never changed).
final reminderSettingsProvider = FutureProvider.autoDispose
    .family<ReminderSettings, String>(
      (ref, uid) => ref.watch(reminderServiceProvider).loadSettings(uid),
    );

/// Known attendance from today onwards, used to skip reminder scheduling on
/// days that are already marked (today, weekly rest handled by the caller,
/// and future leave days).
///
/// Reads come from the local cache. The one exception is a month that has
/// never been cached (for example on the 1st): it is fetched once so future
/// leave days are known, then served from cache like everything else.
Future<Map<String, AttendanceRecord>> reminderRecordsByDate(
  AttendanceRepository repository,
  String uid,
) async {
  final result = <String, AttendanceRecord>{};
  final today = AppDate.todayIst();
  final months = [AppDate.monthStart(today), AppDate.nextMonthStart(today)];

  for (final month in months) {
    var cached = await repository.readMonthCached(uid, month);
    if (cached == null) {
      try {
        await repository.fetchMonth(uid, month);
        cached = await repository.readMonthCached(uid, month);
      } catch (_) {
        // Offline: reminders are scheduled without this month's records.
      }
    }
    final records = cached?.value ?? const <AttendanceRecord>[];
    for (final record in records) {
      final date = DateTime.tryParse(record.date);
      if (date != null && !date.isBefore(today)) {
        result[record.date] = record;
      }
    }
  }
  return result;
}

/// Reloads the staff member's reminder settings and rebuilds the upcoming
/// schedule. Failures are swallowed: reminders are a nudge, never a reason
/// to block attendance or navigation.
Future<void> refreshReminders({
  required ReminderService service,
  required AttendanceRepository repository,
  required Staff staff,
  AppSettingsRepository? settingsRepository,
}) async {
  try {
    final settings = await service.loadSettings(staff.uid);
    AppSettings? deadlineSettings;
    if (settingsRepository != null) {
      try {
        deadlineSettings = await settingsRepository.getSettingsFreshOrCache();
      } catch (_) {
        // Deadline stays unknown: reminders schedule as before.
      }
    }
    final records = await reminderRecordsByDate(repository, staff.uid);
    await service.refreshSchedule(
      staff: staff,
      settings: settings,
      recordsByDate: records,
      deadlineSettings: deadlineSettings,
    );
  } catch (error) {
    debugPrint('Could not refresh reminders: $error');
  }
}
