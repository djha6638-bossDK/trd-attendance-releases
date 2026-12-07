import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/date_utils.dart';

/// Global app settings controlled by an admin (single Firestore document
/// `appSettings/main`, cached locally on every device).
///
/// Currently this holds the daily attendance filling deadline: when
/// [cutoffEnabled] is on, staff can fill today's attendance only until
/// [cutoffMinutes] (minutes after IST midnight). After that they can only
/// send an attendance request for admin approval.
class AppSettings {
  const AppSettings({required this.cutoffEnabled, required this.cutoffMinutes});

  /// No deadline, cutoff at 12:00 PM (720 minutes) when switched on.
  static const AppSettings defaults = AppSettings(
    cutoffEnabled: false,
    cutoffMinutes: 720,
  );

  final bool cutoffEnabled;

  /// Minutes after IST midnight, 0–1439. 720 = 12:00 PM.
  final int cutoffMinutes;

  /// True when filling for today is closed at [nowIst] (an IST wall-clock
  /// instant). The cutoff minute itself is still allowed.
  bool isPastCutoff(DateTime nowIst) {
    if (!cutoffEnabled) {
      return false;
    }
    return nowIst.hour * 60 + nowIst.minute > cutoffMinutes;
  }

  /// Deadline as a clock label, e.g. `12:00 PM`.
  String get cutoffLabel => AppDate.timeLabel(
    DateTime(2000, 1, 1, cutoffMinutes ~/ 60, cutoffMinutes % 60),
  );

  AppSettings copyWith({bool? cutoffEnabled, int? cutoffMinutes}) {
    return AppSettings(
      cutoffEnabled: cutoffEnabled ?? this.cutoffEnabled,
      cutoffMinutes: cutoffMinutes ?? this.cutoffMinutes,
    );
  }

  Map<String, dynamic> toJson() => {
    'cutoffEnabled': cutoffEnabled,
    'cutoffMinutes': cutoffMinutes,
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final minutesRaw = json['cutoffMinutes'];
    final minutes = minutesRaw is num ? minutesRaw.toInt() : 720;
    return AppSettings(
      cutoffEnabled: json['cutoffEnabled'] == true,
      cutoffMinutes: minutes.clamp(0, 1439),
    );
  }

  factory AppSettings.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    return AppSettings.fromJson(doc.data() ?? const <String, dynamic>{});
  }
}
