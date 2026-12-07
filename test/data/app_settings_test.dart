import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/core/date_utils.dart';
import 'package:staff_attendance/data/models/app_settings.dart';

void main() {
  test('defaults have the deadline off at 12:00 PM', () {
    expect(AppSettings.defaults.cutoffEnabled, isFalse);
    expect(AppSettings.defaults.cutoffMinutes, 720);
    expect(AppSettings.defaults.cutoffLabel, '12:00 PM');
  });

  test('cutoff boundary: at the minute is allowed, after is closed', () {
    const settings = AppSettings(cutoffEnabled: true, cutoffMinutes: 720);

    expect(settings.isPastCutoff(DateTime(2026, 12, 7, 11, 59)), isFalse);
    expect(settings.isPastCutoff(DateTime(2026, 12, 7, 12, 0)), isFalse);
    expect(settings.isPastCutoff(DateTime(2026, 12, 7, 12, 1)), isTrue);
    expect(settings.isPastCutoff(DateTime(2026, 12, 7, 23, 59)), isTrue);
  });

  test('disabled deadline never closes filling', () {
    const settings = AppSettings(cutoffEnabled: false, cutoffMinutes: 0);

    expect(settings.isPastCutoff(DateTime(2026, 12, 7, 23, 59)), isFalse);
  });

  test('json round-trip clamps minutes into range', () {
    const settings = AppSettings(cutoffEnabled: true, cutoffMinutes: 615);
    final restored = AppSettings.fromJson(settings.toJson());

    expect(restored.cutoffEnabled, isTrue);
    expect(restored.cutoffMinutes, 615);
    expect(restored.cutoffLabel, '10:15 AM');
    expect(AppSettings.fromJson({'cutoffMinutes': 99999}).cutoffMinutes, 1439);
    expect(AppSettings.fromJson({}).cutoffMinutes, 720);
  });

  test('cutoff label formats midnight and evening times', () {
    expect(
      const AppSettings(cutoffEnabled: true, cutoffMinutes: 0).cutoffLabel,
      '12:00 AM',
    );
    expect(
      const AppSettings(cutoffEnabled: true, cutoffMinutes: 1380).cutoffLabel,
      '11:00 PM',
    );
    // Sanity: labels come from the shared IST label helper.
    expect(
      AppDate.timeLabel(DateTime(2000, 1, 1, 12, 0)),
      AppSettings.defaults.cutoffLabel,
    );
  });
}
