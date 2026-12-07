import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/data/cache/key_value_store.dart';
import 'package:staff_attendance/services/reminder_service.dart';

void main() {
  test('defaults are 9:30 and 11:30, both enabled', () {
    expect(ReminderSettings.defaults.first.enabled, isTrue);
    expect(ReminderSettings.defaults.first.hour, 9);
    expect(ReminderSettings.defaults.first.minute, 30);
    expect(ReminderSettings.defaults.second.enabled, isTrue);
    expect(ReminderSettings.defaults.second.hour, 11);
    expect(ReminderSettings.defaults.second.minute, 30);
  });

  test('settings round-trip through encode and decode', () {
    const settings = ReminderSettings(
      first: ReminderSlot(enabled: true, hour: 8, minute: 15),
      second: ReminderSlot(enabled: false, hour: 17, minute: 45),
    );

    final decoded = ReminderSettings.decode(settings.encode());

    expect(decoded.first.enabled, isTrue);
    expect(decoded.first.hour, 8);
    expect(decoded.first.minute, 15);
    expect(decoded.second.enabled, isFalse);
    expect(decoded.second.hour, 17);
    expect(decoded.second.minute, 45);
  });

  test('missing or corrupt stored settings fall back to defaults', () {
    for (final raw in [null, '', 'not json', '{"first": 42}']) {
      final decoded = ReminderSettings.decode(raw);
      expect(decoded.first.hour, 9, reason: 'raw: $raw');
      expect(decoded.first.minute, 30, reason: 'raw: $raw');
      expect(decoded.second.hour, 11, reason: 'raw: $raw');
      expect(decoded.second.minute, 30, reason: 'raw: $raw');
    }
  });

  test('partial settings keep defaults for missing fields', () {
    final decoded = ReminderSettings.decode('{"first": {"hour": 7}}');

    expect(decoded.first.hour, 7);
    expect(decoded.first.minute, 30);
    expect(decoded.first.enabled, isTrue);
    expect(decoded.second.hour, 11);
    expect(decoded.second.minute, 30);
  });

  test('notification ids are stable and unique per slot and date', () {
    final day = DateTime(2026, 12, 7);
    final first = ReminderService.notificationIdFor(day, 0);
    final second = ReminderService.notificationIdFor(day, 1);

    expect(second, first + 1);
    expect(ReminderService.notificationIdFor(day, 0), first);
    expect(
      ReminderService.notificationIdFor(DateTime(2026, 12, 8), 0),
      isNot(first),
    );
    expect(
      ReminderService.notificationIdFor(DateTime(2026, 12, 8), 0),
      isNot(second),
    );
  });

  test(
    'permission prompt flag defaults false and sticks once marked',
    () async {
      final service = ReminderService(InMemoryKeyValueStore());

      expect(await service.permissionPromptShown('uid-1'), isFalse);
      await service.markPermissionPromptShown('uid-1');
      expect(await service.permissionPromptShown('uid-1'), isTrue);
      expect(await service.permissionPromptShown('uid-2'), isFalse);
    },
  );

  test('slot copyWith clamps time values', () {
    const slot = ReminderSlot(enabled: true, hour: 9, minute: 30);

    final updated = slot.copyWith(hour: 25, minute: -5, enabled: false);

    expect(updated.hour, 23);
    expect(updated.minute, 0);
    expect(updated.enabled, isFalse);
  });
}
