import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../core/firestore_paths.dart';
import '../models/staff_directory_entry.dart';

/// Lookup port for the office staff directory, abstracted so screens and
/// registration can be tested with a fake.
abstract interface class StaffDirectoryGateway {
  /// Returns the directory entry for [empId] (normalised here), or null
  /// when there is no such record (or the lookup could not be completed,
  /// in which case signup simply falls back to manual entry).
  Future<StaffDirectoryEntry?> fetchByEmpId(String empId);
}

/// Firestore-backed directory: one document per employee ID in
/// `staffDirectory`. Single-document reads only (no listing from the app).
class FirestoreStaffDirectoryGateway implements StaffDirectoryGateway {
  FirestoreStaffDirectoryGateway(this._db);

  final FirebaseFirestore _db;

  @override
  Future<StaffDirectoryEntry?> fetchByEmpId(String empId) async {
    final normalized = StaffDirectoryEntry.normalizeEmpId(empId);
    if (normalized.isEmpty) {
      return null;
    }
    try {
      final doc = await _db
          .collection(FirestorePaths.staffDirectory)
          .doc(normalized)
          .get();
      if (!doc.exists) {
        return null;
      }
      return StaffDirectoryEntry.fromDoc(doc);
    } catch (error) {
      debugPrint('Staff directory lookup failed: $error');
      return null;
    }
  }
}
