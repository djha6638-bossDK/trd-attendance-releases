import 'package:cloud_firestore/cloud_firestore.dart';

/// One office staff record used to prefill signup:
/// emp number → name/designation (and the role the account will get).
///
/// Stored in the `staffDirectory` collection (one doc per employee ID),
/// seeded by an admin script; the app only reads single documents by ID.
class StaffDirectoryEntry {
  const StaffDirectoryEntry({
    required this.empId,
    required this.name,
    required this.designation,
    required this.workingUnder,
    required this.gradePayLevel,
    required this.role,
  });

  final String empId;
  final String name;
  final String designation;
  final String workingUnder;
  final String gradePayLevel;

  /// `staff` or `admin` — the role the account is created with.
  final String role;

  bool get isAdmin => role == 'admin';

  static String normalizeEmpId(String value) => value.trim().toUpperCase();

  factory StaffDirectoryEntry.fromMap(
    Map<String, dynamic> data, {
    String? empId,
  }) {
    return StaffDirectoryEntry(
      empId: empId ?? (data['empId'] ?? '').toString(),
      name: (data['name'] ?? '').toString(),
      designation: (data['designation'] ?? '').toString(),
      workingUnder: (data['workingUnder'] ?? '').toString(),
      gradePayLevel: (data['gradePayLevel'] ?? '').toString(),
      role: data['role'] == 'admin' ? 'admin' : 'staff',
    );
  }

  factory StaffDirectoryEntry.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    return StaffDirectoryEntry.fromMap(
      doc.data() ?? const <String, dynamic>{},
      empId: doc.id,
    );
  }
}
