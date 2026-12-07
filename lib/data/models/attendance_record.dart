import 'package:cloud_firestore/cloud_firestore.dart';

enum AttendanceStatus {
  onDuty('on_duty', 'On duty'),
  rest('rest', 'Rest'),
  leave('leave', 'Leave');

  const AttendanceStatus(this.value, this.label);

  final String value;
  final String label;

  static AttendanceStatus? fromValue(String? value) {
    // Records saved before Rest/Leave existed used 'off_duty'. Those days
    // are shown as Rest so old history stays readable.
    if (value == 'off_duty') {
      return AttendanceStatus.rest;
    }
    for (final status in AttendanceStatus.values) {
      if (status.value == value) {
        return status;
      }
    }
    return null;
  }
}

class AttendanceRecord {
  const AttendanceRecord({
    required this.id,
    required this.uid,
    required this.phone,
    required this.empId,
    required this.staffName,
    required this.date,
    required this.status,
    required this.station,
    required this.remark,
    required this.markedAt,
    required this.updatedAt,
    required this.source,
  });

  final String id;
  final String uid;
  final String phone;
  final String empId;
  final String staffName;

  /// IST date key in `yyyy-MM-dd` format.
  final String date;
  final AttendanceStatus status;

  /// Free-text working station, entered by the staff member when on duty.
  final String? station;
  final String? remark;
  final DateTime? markedAt;
  final DateTime? updatedAt;

  /// `self` for staff-marked entries; `admin` for future admin corrections.
  final String source;

  bool get isOnDuty => status == AttendanceStatus.onDuty;

  bool get isRest => status == AttendanceStatus.rest;

  bool get isLeave => status == AttendanceStatus.leave;

  bool get hasStation => station != null && station!.isNotEmpty;

  DateTime get dateValue => DateTime.parse(date);

  /// True when the server version has the same user-editable content.
  ///
  /// Timestamps are ignored because a queued offline write is acknowledged
  /// with a new server timestamp.
  bool hasSameContentAs(AttendanceRecord other) {
    return uid == other.uid &&
        date == other.date &&
        status == other.status &&
        station == other.station &&
        remark == other.remark;
  }

  /// Used by both Firestore parsing and the local JSON cache.
  factory AttendanceRecord.fromMap(Map<String, dynamic> data, {String? id}) {
    return AttendanceRecord(
      id: id ?? (data['id'] ?? '').toString(),
      uid: (data['uid'] ?? '').toString(),
      phone: (data['phone'] ?? '').toString(),
      empId: (data['empId'] ?? '').toString(),
      staffName: (data['staffName'] ?? '').toString(),
      date: (data['date'] ?? '').toString(),
      status:
          AttendanceStatus.fromValue(data['status']?.toString()) ??
          AttendanceStatus.rest,
      station: _asNullableString(data['station']),
      remark: _asNullableString(data['remark']),
      markedAt: _asDateTime(data['markedAt']),
      updatedAt: _asDateTime(data['updatedAt']),
      source: (data['source'] ?? 'self').toString(),
    );
  }

  factory AttendanceRecord.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    return AttendanceRecord.fromMap(
      doc.data() ?? const <String, dynamic>{},
      id: doc.id,
    );
  }

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) =>
      AttendanceRecord.fromMap(json);

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'uid': uid,
      'phone': phone,
      'empId': empId,
      'staffName': staffName,
      'date': date,
      'status': status.value,
      'station': station,
      'remark': remark,
      'markedAt': markedAt?.toUtc().toIso8601String(),
      'updatedAt': updatedAt?.toUtc().toIso8601String(),
      'source': source,
    };
  }

  static String? _asNullableString(Object? value) {
    if (value == null) {
      return null;
    }
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  static DateTime? _asDateTime(Object? value) {
    if (value is Timestamp) {
      return value.toDate();
    }
    if (value is DateTime) {
      return value;
    }
    if (value is String) {
      return DateTime.tryParse(value);
    }
    return null;
  }
}
