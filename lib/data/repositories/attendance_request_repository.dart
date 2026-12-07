import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../core/date_utils.dart';
import '../../core/firestore_paths.dart';
import '../cache/cache_keys.dart';
import '../cache/key_value_store.dart';
import '../models/attendance_record.dart';
import '../models/attendance_request.dart';
import '../models/staff.dart';

/// Late attendance requests: a staff member whose filling deadline has
/// passed asks the admin to mark the day instead. One document per staff
/// per date in `attendanceRequests` (`<yyyy-MM-dd>_<uid>`), decided by an
/// admin (approve writes the real attendance record).
class AttendanceRequestRepository {
  AttendanceRequestRepository(this._db, this._store);

  final FirebaseFirestore _db;
  final KeyValueStore _store;

  CollectionReference<Map<String, dynamic>> get _requests =>
      _db.collection(FirestorePaths.attendanceRequests);

  CollectionReference<Map<String, dynamic>> get _attendance =>
      _db.collection(FirestorePaths.attendance);

  /// Creates (or rewrites while still pending) the caller's request for
  /// [dateKey]. A decided request is final and is never overwritten here;
  /// callers check the current state first.
  Future<void> createMine({
    required Staff staff,
    required String dateKey,
    required AttendanceStatus status,
    String? station,
    String? leaveFrom,
    String? leaveTo,
    required String reason,
  }) async {
    final trimmedStation = station?.trim();
    if (status == AttendanceStatus.onDuty &&
        (trimmedStation == null || trimmedStation.isEmpty)) {
      throw ArgumentError('A working station is required when on duty.');
    }
    final trimmedReason = reason.trim();
    if (trimmedReason.length < 3) {
      throw ArgumentError('Please write a reason for the request.');
    }

    final docRef = _requests.doc(
      FirestorePaths.attendanceRequestId(dateKey, staff.uid),
    );
    await docRef.set({
      'uid': staff.uid,
      'empId': staff.empId,
      'staffName': staff.name,
      'phone': staff.phone,
      'date': dateKey,
      'status': status.value,
      'station': status == AttendanceStatus.onDuty ? trimmedStation : null,
      'leaveFrom': status == AttendanceStatus.leave ? leaveFrom : null,
      'leaveTo': status == AttendanceStatus.leave ? leaveTo : null,
      'reason': trimmedReason,
      'state': AttendanceRequestState.pending.value,
      'requestedAt': FieldValue.serverTimestamp(),
      'decidedAt': null,
      'decidedByUid': null,
      'decidedByName': null,
      'adminRemark': null,
    }, SetOptions(merge: true));
  }

  /// The caller's own requests, newest first.
  Stream<List<AttendanceRequest>> watchMine(String uid) {
    return _requests
        .where('uid', isEqualTo: uid)
        .orderBy('requestedAt', descending: true)
        .limit(30)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs.map(AttendanceRequest.fromDoc).toList(),
        );
  }

  /// All pending requests for the admin inbox, oldest first.
  Stream<List<AttendanceRequest>> watchPending() {
    return _requests
        .where('state', isEqualTo: AttendanceRequestState.pending.value)
        .orderBy('requestedAt')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs.map(AttendanceRequest.fromDoc).toList(),
        );
  }

  /// Approves or rejects a request. Approval writes the real attendance
  /// record(s) from the proposed data in the same batch; rejection only
  /// updates the request. Admin identity is stamped for the staff member
  /// to see ("rejected by {admin name}").
  Future<void> decide({
    required AttendanceRequest request,
    required Staff admin,
    required bool approve,
    String? adminRemark,
  }) async {
    final batch = _db.batch();
    final requestRef = _requests.doc(request.id);
    final trimmedRemark = adminRemark?.trim();

    batch.update(requestRef, {
      'state': approve
          ? AttendanceRequestState.approved.value
          : AttendanceRequestState.rejected.value,
      'decidedAt': FieldValue.serverTimestamp(),
      'decidedByUid': admin.uid,
      'decidedByName': admin.name,
      'adminRemark': (trimmedRemark == null || trimmedRemark.isEmpty)
          ? null
          : trimmedRemark,
    });

    if (approve) {
      // Preserve an existing record's markedAt (same rule as self saves):
      // read each target first, then write preserving it on update.
      final targets = _targetDates(request);
      final existing = <String, bool>{};
      for (final dateKey in targets) {
        final snap = await _attendance
            .doc(FirestorePaths.attendanceId(dateKey, request.uid))
            .get(const GetOptions(source: Source.server));
        existing[dateKey] = snap.exists;
      }
      for (final dateKey in targets) {
        final ref = _attendance.doc(
          FirestorePaths.attendanceId(dateKey, request.uid),
        );
        final data = <String, dynamic>{
          'uid': request.uid,
          'phone': request.phone,
          'empId': request.empId,
          'staffName': request.staffName,
          'date': dateKey,
          'status': request.status.value,
          'station': request.status == AttendanceStatus.onDuty
              ? request.station
              : null,
          'remark': request.reason,
          'updatedAt': FieldValue.serverTimestamp(),
          'source': 'admin_approved',
        };
        if (existing[dateKey] != true) {
          data['markedAt'] = FieldValue.serverTimestamp();
          data['createdAt'] = FieldValue.serverTimestamp();
        }
        batch.set(ref, data, SetOptions(merge: true));
      }
    }

    await batch.commit();
  }

  List<String> _targetDates(AttendanceRequest request) {
    if (request.status != AttendanceStatus.leave ||
        request.leaveFrom == null ||
        request.leaveTo == null) {
      return [request.date];
    }
    final from = DateTime.tryParse(request.leaveFrom!);
    final to = DateTime.tryParse(request.leaveTo!);
    if (from == null || to == null || to.isBefore(from)) {
      return [request.date];
    }
    final dates = <String>[];
    for (
      var day = from;
      !day.isAfter(to);
      day = DateTime(day.year, day.month, day.day + 1)
    ) {
      dates.add(AppDate.key(day));
    }
    return dates;
  }

  // ---------------------------------------------------------------------------
  // Seen tracking for the staff bell (rejected requests turn it red until
  // the staff member has opened their request history).
  // ---------------------------------------------------------------------------

  Future<Set<String>> seenRequestIds(String uid) async {
    try {
      final raw = await _store.getString(CacheKeys.seenRequests(uid));
      if (raw == null || raw.isEmpty) {
        return const <String>{};
      }
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return const <String>{};
      }
      return decoded.map((value) => value.toString()).toSet();
    } catch (_) {
      return const <String>{};
    }
  }

  Future<void> markRequestsSeen(String uid, Iterable<String> ids) async {
    if (ids.isEmpty) {
      return;
    }
    try {
      final seen = await seenRequestIds(uid);
      seen.addAll(ids);
      await _store.setString(
        CacheKeys.seenRequests(uid),
        jsonEncode(seen.toList()),
      );
    } catch (error) {
      debugPrint('Could not mark requests seen: $error');
    }
  }
}
