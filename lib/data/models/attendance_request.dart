import 'package:cloud_firestore/cloud_firestore.dart';

import 'attendance_record.dart';

enum AttendanceRequestState {
  pending('pending'),
  approved('approved'),
  rejected('rejected');

  const AttendanceRequestState(this.value);

  final String value;

  static AttendanceRequestState fromValue(String? value) {
    for (final state in AttendanceRequestState.values) {
      if (state.value == value) {
        return state;
      }
    }
    return AttendanceRequestState.pending;
  }
}

/// A staff member's request to mark attendance for a date whose filling
/// deadline has already passed. One document per staff per date
/// (`<yyyy-MM-dd>_<uid>` in the `attendanceRequests` collection); the admin
/// approves (which writes the real attendance) or rejects it.
class AttendanceRequest {
  const AttendanceRequest({
    required this.id,
    required this.uid,
    required this.empId,
    required this.staffName,
    required this.phone,
    required this.date,
    required this.status,
    required this.station,
    required this.leaveFrom,
    required this.leaveTo,
    required this.reason,
    required this.state,
    this.requestedAt,
    this.decidedAt,
    this.decidedByUid,
    this.decidedByName,
    this.adminRemark,
  });

  final String id;
  final String uid;
  final String empId;
  final String staffName;
  final String phone;

  /// Target attendance date (`yyyy-MM-dd`, IST). For leave requests this is
  /// the first proposed leave date.
  final String date;
  final AttendanceStatus status;
  final String? station;
  final String? leaveFrom;
  final String? leaveTo;
  final String reason;
  final AttendanceRequestState state;
  final DateTime? requestedAt;
  final DateTime? decidedAt;
  final String? decidedByUid;
  final String? decidedByName;
  final String? adminRemark;

  bool get isPending => state == AttendanceRequestState.pending;
  bool get isApproved => state == AttendanceRequestState.approved;
  bool get isRejected => state == AttendanceRequestState.rejected;

  factory AttendanceRequest.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};
    return AttendanceRequest(
      id: doc.id,
      uid: (data['uid'] ?? '').toString(),
      empId: (data['empId'] ?? '').toString(),
      staffName: (data['staffName'] ?? '').toString(),
      phone: (data['phone'] ?? '').toString(),
      date: (data['date'] ?? '').toString(),
      status:
          AttendanceStatus.fromValue(data['status']?.toString()) ??
          AttendanceStatus.rest,
      station: _asNullableString(data['station']),
      leaveFrom: _asNullableString(data['leaveFrom']),
      leaveTo: _asNullableString(data['leaveTo']),
      reason: (data['reason'] ?? '').toString(),
      state: AttendanceRequestState.fromValue(data['state']?.toString()),
      requestedAt: _asDateTime(data['requestedAt']),
      decidedAt: _asDateTime(data['decidedAt']),
      decidedByUid: _asNullableString(data['decidedByUid']),
      decidedByName: _asNullableString(data['decidedByName']),
      adminRemark: _asNullableString(data['adminRemark']),
    );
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
