import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/date_utils.dart';

class Staff {
  const Staff({
    required this.uid,
    required this.empId,
    required this.name,
    required this.designation,
    required this.phone,
    required this.role,
    required this.active,
    required this.mustChangePassword,
    this.restDay = 'not_fixed',
    this.hiddenByAdmin = false,
  });

  /// Rest day is not fixed (rotating duty) — reminders apply every day.
  static const String restDayNotFixed = 'not_fixed';

  /// Weekly rest day keys in [DateTime.weekday] order (Monday first).
  static const List<String> restDayKeys = [
    'monday',
    'tuesday',
    'wednesday',
    'thursday',
    'friday',
    'saturday',
    'sunday',
  ];

  /// Every value the rest day selector can store, weakest commitment last.
  static const List<String> allRestDayKeys = [
    'monday',
    'tuesday',
    'wednesday',
    'thursday',
    'friday',
    'saturday',
    'sunday',
    restDayNotFixed,
  ];

  /// Normalises any stored/server value to a known rest day key.
  static String normalizeRestDay(String? value) =>
      value != null && restDayKeys.contains(value) ? value : restDayNotFixed;

  /// Human label for a rest day key, e.g. `sunday` → `Sunday`.
  static String labelForRestDay(String value) {
    return switch (normalizeRestDay(value)) {
      'monday' => 'Monday',
      'tuesday' => 'Tuesday',
      'wednesday' => 'Wednesday',
      'thursday' => 'Thursday',
      'friday' => 'Friday',
      'saturday' => 'Saturday',
      'sunday' => 'Sunday',
      _ => 'Not fixed',
    };
  }

  final String uid;
  final String empId;
  final String name;
  final String designation;
  final String phone;
  final String role;
  final bool active;
  final bool mustChangePassword;

  /// Weekly rest day key (`monday`…`sunday`) or [restDayNotFixed].
  final String restDay;

  /// Hidden from the admin dashboard list by an admin (visibility only;
  /// the account itself is untouched). Managed in the admin Hidden staff
  /// screen.
  final bool hiddenByAdmin;

  /// [DateTime.weekday] number (1 = Monday) of the weekly rest day, or null
  /// when the rest day is not fixed.
  int? get restWeekday {
    final index = restDayKeys.indexOf(restDay);
    return index < 0 ? null : index + 1;
  }

  bool isRestDay(DateTime date) =>
      restWeekday != null && date.weekday == restWeekday;

  String get restDayLabel => labelForRestDay(restDay);

  bool get isAdmin => role == 'admin';

  String get firstName {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return 'Staff';
    }
    return trimmed.split(RegExp(r'\s+')).first;
  }

  String get initials => AppDate.initials(name);

  Staff copyWith({
    bool? mustChangePassword,
    String? restDay,
    bool? hiddenByAdmin,
  }) {
    return Staff(
      uid: uid,
      empId: empId,
      name: name,
      designation: designation,
      phone: phone,
      role: role,
      active: active,
      mustChangePassword: mustChangePassword ?? this.mustChangePassword,
      restDay: restDay != null ? normalizeRestDay(restDay) : this.restDay,
      hiddenByAdmin: hiddenByAdmin ?? this.hiddenByAdmin,
    );
  }

  /// Used by both Firestore parsing and the local JSON cache.
  factory Staff.fromMap(Map<String, dynamic> data, {String? uid}) {
    return Staff(
      uid: uid ?? (data['uid'] ?? '').toString(),
      empId: (data['empId'] ?? '').toString(),
      name: (data['name'] ?? '').toString(),
      designation: (data['designation'] ?? '').toString(),
      phone: (data['phone'] ?? '').toString(),
      role: (data['role'] ?? 'staff').toString(),
      active: data['active'] == true,
      mustChangePassword: data['mustChangePassword'] == true,
      restDay: normalizeRestDay(data['restDay']?.toString()),
      hiddenByAdmin: data['hiddenByAdmin'] == true,
    );
  }

  factory Staff.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    return Staff.fromMap(doc.data() ?? const <String, dynamic>{}, uid: doc.id);
  }

  factory Staff.fromJson(Map<String, dynamic> json) => Staff.fromMap(json);

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'uid': uid,
      'empId': empId,
      'name': name,
      'designation': designation,
      'phone': phone,
      'role': role,
      'active': active,
      'mustChangePassword': mustChangePassword,
      'restDay': restDay,
      'hiddenByAdmin': hiddenByAdmin,
    };
  }
}
