import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../core/date_utils.dart';
import '../data/cache/key_value_store.dart';
import '../data/models/app_settings.dart';
import '../data/models/attendance_record.dart';
import '../data/models/staff.dart';

/// One daily reminder time. A staff member has at most two slots.
class ReminderSlot {
  const ReminderSlot({
    required this.enabled,
    required this.hour,
    required this.minute,
  });

  final bool enabled;
  final int hour;
  final int minute;

  ReminderSlot copyWith({bool? enabled, int? hour, int? minute}) {
    return ReminderSlot(
      enabled: enabled ?? this.enabled,
      hour: (hour ?? this.hour).clamp(0, 23),
      minute: (minute ?? this.minute).clamp(0, 59),
    );
  }

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'hour': hour,
    'minute': minute,
  };

  factory ReminderSlot.fromJson(
    Map<String, dynamic> json,
    ReminderSlot fallback,
  ) {
    final enabledRaw = json['enabled'];
    final hourRaw = json['hour'];
    final minuteRaw = json['minute'];
    return ReminderSlot(
      enabled: enabledRaw is bool ? enabledRaw : fallback.enabled,
      hour: hourRaw is num ? hourRaw.toInt().clamp(0, 23) : fallback.hour,
      minute: minuteRaw is num
          ? minuteRaw.toInt().clamp(0, 59)
          : fallback.minute,
    );
  }
}

/// The two daily reminder times for one staff member.
///
/// Both slots default to ON at 9:30 AM and 11:30 AM IST.
class ReminderSettings {
  const ReminderSettings({required this.first, required this.second});

  static const ReminderSettings defaults = ReminderSettings(
    first: ReminderSlot(enabled: true, hour: 9, minute: 30),
    second: ReminderSlot(enabled: true, hour: 11, minute: 30),
  );

  final ReminderSlot first;
  final ReminderSlot second;

  List<ReminderSlot> get slots => [first, second];

  ReminderSettings copyWith({ReminderSlot? first, ReminderSlot? second}) {
    return ReminderSettings(
      first: first ?? this.first,
      second: second ?? this.second,
    );
  }

  String encode() =>
      jsonEncode({'first': first.toJson(), 'second': second.toJson()});

  /// Decodes stored settings, falling back to defaults field by field so a
  /// corrupt or partial value never breaks reminders.
  factory ReminderSettings.decode(String? raw) {
    if (raw == null || raw.isEmpty) {
      return defaults;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return defaults;
      }
      final firstJson = decoded['first'];
      final secondJson = decoded['second'];
      return ReminderSettings(
        first: firstJson is Map<String, dynamic>
            ? ReminderSlot.fromJson(firstJson, defaults.first)
            : defaults.first,
        second: secondJson is Map<String, dynamic>
            ? ReminderSlot.fromJson(secondJson, defaults.second)
            : defaults.second,
      );
    } catch (_) {
      return defaults;
    }
  }
}

/// Schedules on-device attendance reminder notifications.
///
/// Everything runs locally with Android alarms: no server, no per-message
/// cost and no paid subscription is involved at any scale.
///
/// [refreshSchedule] rebuilds the next [scheduleDaysAhead] days each time it
/// runs (app launch, attendance saved, settings changed). A day never gets a
/// reminder when attendance is already recorded for it, or when it is the
/// staff member's weekly rest day.
class ReminderService {
  ReminderService(this._store);

  final KeyValueStore _store;
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  Future<bool>? _initFuture;
  tz.Location? _location;

  /// Serialises schedule rebuilds so two overlapping refreshes (for example
  /// the launch top-up and a settings change) cannot cancel each other's
  /// notifications halfway through.
  Future<void> _scheduleQueue = Future<void>.value();

  static const String _channelId = 'attendance_reminders';
  static const String _channelName = 'Attendance reminders';
  static const String _title = 'Mark your attendance';
  static const String _body =
      "Today's attendance is not marked yet. Tap to complete it.";

  /// How far ahead reminders are scheduled. Every app launch tops this up,
  /// so reminders keep working even if the app is not opened for weeks as
  /// long as it is opened once inside this window.
  static const int scheduleDaysAhead = 30;

  static String _keyFor(String uid) => 'trd.reminders.v1.$uid';

  /// Deterministic notification id for one slot on one date, so a specific
  /// day's reminders can be cancelled without touching other days.
  static int notificationIdFor(DateTime day, int slotIndex) {
    final dayNumber = DateTime.utc(
      day.year,
      day.month,
      day.day,
    ).difference(DateTime.utc(2020)).inDays;
    return dayNumber * 2 + slotIndex + 1;
  }

  Future<ReminderSettings> loadSettings(String uid) async {
    try {
      final raw = await _store.getString(_keyFor(uid));
      return ReminderSettings.decode(raw);
    } catch (_) {
      return ReminderSettings.defaults;
    }
  }

  Future<void> saveSettings(String uid, ReminderSettings settings) async {
    try {
      await _store.setString(_keyFor(uid), settings.encode());
    } catch (error) {
      debugPrint('Could not save reminder settings: $error');
    }
  }

  static String _permissionAskedKeyFor(String uid) =>
      'trd.reminders.permAsked.v1.$uid';

  /// Whether local notification scheduling works in this environment.
  /// False in widget tests and other places without the plugin, where
  /// permission prompts must be skipped silently.
  Future<bool> isAvailable() => _ensureInitialized();

  /// Whether the one-time first-login permission prompt was already shown
  /// for this user on this device.
  Future<bool> permissionPromptShown(String uid) async {
    try {
      return await _store.getString(_permissionAskedKeyFor(uid)) == '1';
    } catch (_) {
      return false;
    }
  }

  Future<void> markPermissionPromptShown(String uid) async {
    try {
      await _store.setString(_permissionAskedKeyFor(uid), '1');
    } catch (_) {
      // A failed write only means the prompt may appear again next launch.
    }
  }

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<bool> _ensureInitialized() {
    if (_initialized) {
      return Future.value(true);
    }
    // Memoise the in-flight initialisation: splash scheduling and the home
    // settings card can both ask at the same time, and the plugin/timezone
    // setup must only run once.
    return _initFuture ??= _doInitialize().then((ok) {
      if (!ok) {
        _initFuture = null;
      }
      return ok;
    });
  }

  Future<bool> _doInitialize() async {
    try {
      tz_data.initializeTimeZones();
      _location = tz.getLocation('Asia/Kolkata');
      tz.setLocalLocation(_location!);
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
        // Opening the app from a reminder is enough: the splash routing
        // already sends unmarked users to the attendance sheet.
        onDidReceiveNotificationResponse: (_) {},
      );
      _initialized = true;
      return true;
    } catch (error) {
      debugPrint('Reminder notifications unavailable: $error');
      return false;
    }
  }

  /// Whether the app is allowed to post notifications (Android 13+ needs the
  /// runtime permission first). Returns false when notifications are
  /// unavailable in this environment (for example widget tests).
  Future<bool> notificationsEnabled() async {
    if (!await _ensureInitialized()) {
      return false;
    }
    try {
      return await _android?.areNotificationsEnabled() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Asks for the notification permission. Must be called from a user action
  /// (a toggle or an explicit button), never silently at launch.
  Future<bool> requestNotificationPermission() async {
    if (!await _ensureInitialized()) {
      return false;
    }
    try {
      return await _android?.requestNotificationsPermission() ?? false;
    } catch (error) {
      debugPrint('Notification permission request failed: $error');
      return false;
    }
  }

  Future<bool> canScheduleExact() async {
    if (!await _ensureInitialized()) {
      return false;
    }
    try {
      return await _android?.canScheduleExactNotifications() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens the system page where the exact-alarm permission can be granted
  /// (Android 14+). Only call this from an explicit user action.
  Future<bool> requestExactAlarmPermission() async {
    if (!await _ensureInitialized()) {
      return false;
    }
    try {
      return await _android?.requestExactAlarmsPermission() ?? false;
    } catch (error) {
      debugPrint('Exact alarm permission request failed: $error');
      return false;
    }
  }

  /// Cancels both reminder slots for one date.
  Future<void> cancelRemindersForDate(DateTime day) async {
    if (!await _ensureInitialized()) {
      return;
    }
    try {
      await _plugin.cancel(id: notificationIdFor(day, 0));
      await _plugin.cancel(id: notificationIdFor(day, 1));
    } catch (error) {
      debugPrint('Could not cancel reminders: $error');
    }
  }

  Future<void> cancelAllReminders() async {
    if (!await _ensureInitialized()) {
      return;
    }
    try {
      await _plugin.cancelAll();
    } catch (error) {
      debugPrint('Could not cancel reminders: $error');
    }
  }

  /// Rebuilds all upcoming reminders for [staff] from [settings].
  ///
  /// [recordsByDate] holds known attendance (including future leave) keyed by
  /// `yyyy-MM-dd`; those dates are skipped. The weekly rest day is skipped
  /// too. Times that have already passed today are not scheduled.
  Future<void> refreshSchedule({
    required Staff staff,
    required ReminderSettings settings,
    required Map<String, AttendanceRecord> recordsByDate,
    AppSettings? deadlineSettings,
  }) {
    final run = _scheduleQueue.then(
      (_) => _refreshScheduleNow(
        staff: staff,
        settings: settings,
        recordsByDate: recordsByDate,
        deadlineSettings: deadlineSettings,
      ),
    );
    _scheduleQueue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<void> _refreshScheduleNow({
    required Staff staff,
    required ReminderSettings settings,
    required Map<String, AttendanceRecord> recordsByDate,
    AppSettings? deadlineSettings,
  }) async {
    if (!await _ensureInitialized()) {
      return;
    }
    try {
      await _plugin.cancelAll();

      final exact = await canScheduleExact();
      final mode = exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;
      final location = _location!;
      final now = tz.TZDateTime.now(location);
      final today = AppDate.todayIst();
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: 'Reminders to mark daily attendance',
          importance: Importance.high,
          priority: Priority.high,
          styleInformation: const BigTextStyleInformation(_body),
        ),
      );

      final slots = settings.slots;
      final deadline = deadlineSettings;
      final cutoffMinutes = (deadline != null && deadline.cutoffEnabled)
          ? deadline.cutoffMinutes
          : null;
      for (var offset = 0; offset < scheduleDaysAhead; offset++) {
        final day = DateTime(today.year, today.month, today.day + offset);
        if (staff.isRestDay(day)) {
          continue;
        }
        if (recordsByDate.containsKey(AppDate.key(day))) {
          continue;
        }
        for (var index = 0; index < slots.length; index++) {
          final slot = slots[index];
          if (!slot.enabled) {
            continue;
          }
          // Reminders after the admin filling deadline are pointless.
          if (cutoffMinutes != null &&
              slot.hour * 60 + slot.minute > cutoffMinutes) {
            continue;
          }
          // Two slots set to the same time should only notify once.
          if (index > 0) {
            final previous = slots[index - 1];
            if (previous.enabled &&
                previous.hour == slot.hour &&
                previous.minute == slot.minute) {
              continue;
            }
          }
          final when = tz.TZDateTime(
            location,
            day.year,
            day.month,
            day.day,
            slot.hour,
            slot.minute,
          );
          if (!when.isAfter(now)) {
            continue;
          }
          await _plugin.zonedSchedule(
            id: notificationIdFor(day, index),
            scheduledDate: when,
            notificationDetails: details,
            androidScheduleMode: mode,
            title: _title,
            body: _body,
            payload: 'attendance-reminder',
          );
        }
      }
    } catch (error) {
      debugPrint('Could not schedule reminders: $error');
    }
  }
}
