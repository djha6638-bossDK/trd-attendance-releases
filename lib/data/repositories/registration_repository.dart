import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/firestore_paths.dart';
import '../models/staff.dart';
import 'auth_repository.dart';
import 'staff_directory_repository.dart';

/// Creates a staff account from inside the app.
///
/// Registration creates the Firebase Auth user first, then reserves the
/// employee id and writes the staff profile in one Firestore transaction.
/// If the profile write fails, the new Auth user is removed so the employee
/// id can be used again.
class RegistrationRepository {
  RegistrationRepository(this._auth, this._db, {this._directoryGateway});

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final StaffDirectoryGateway? _directoryGateway;

  static final RegExp _empIdPattern = RegExp(
    r'^[A-Z0-9][A-Z0-9._-]{1,18}[A-Z0-9]$',
  );

  Future<UserCredential> register({
    required String empId,
    required String name,
    required String password,
    required String restDay,
    required String designation,
  }) async {
    final displayEmpId = empId.trim().toUpperCase();
    final displayName = name.trim();
    final displayDesignation = designation.trim();

    if (!_empIdPattern.hasMatch(displayEmpId)) {
      throw const RegistrationException(
        'Use 3–20 characters for the employee ID.',
      );
    }
    if (displayName.length < 2) {
      throw const RegistrationException('Enter your full name.');
    }
    if (displayName.length > 80) {
      throw const RegistrationException(
        'Name is too long (maximum 80 characters).',
      );
    }
    if (displayDesignation.length < 2) {
      throw const RegistrationException('Enter your designation.');
    }
    if (displayDesignation.length > 60) {
      throw const RegistrationException(
        'Designation is too long (maximum 60 characters).',
      );
    }
    if (password.length < 6) {
      throw const RegistrationException(
        'Password must be at least 6 characters.',
      );
    }

    final directoryEntry = await _directoryGateway?.fetchByEmpId(displayEmpId);
    final role = directoryEntry?.role ?? 'staff';

    final credential = await _auth.createUserWithEmailAndPassword(
      email: AuthRepository.emailForEmpId(displayEmpId),
      password: password,
    );
    final user = credential.user;
    if (user == null) {
      throw const RegistrationException(
        'Account could not be created. Please try again.',
      );
    }

    try {
      await _createProfile(
        user: user,
        empId: displayEmpId,
        name: displayName,
        restDay: restDay,
        designation: displayDesignation,
        // Role comes from the staff directory (seeded office records);
        // employee numbers without a directory entry register as staff.
        // Security rules enforce the same role server-side.
        role: role,
      );
    } catch (error) {
      await _deleteAuthUser(user);
      rethrow;
    }

    // Only used in the Firebase console. A failure here must not fail an
    // otherwise complete registration.
    try {
      await user.updateDisplayName(displayName);
    } catch (_) {
      // Ignore.
    }

    return credential;
  }

  Future<void> _createProfile({
    required User user,
    required String empId,
    required String name,
    required String restDay,
    required String designation,
    required String role,
  }) {
    return _db.runTransaction((transaction) async {
      final empIdRef = _db.collection(FirestorePaths.employeeIds).doc(empId);
      final empIdDoc = await transaction.get(empIdRef);
      if (empIdDoc.exists) {
        throw const RegistrationException(
          'This employee ID is already registered. Please sign in instead.',
        );
      }

      transaction.set(_db.collection(FirestorePaths.staff).doc(user.uid), {
        'uid': user.uid,
        'empId': empId,
        'name': name,
        'designation': designation.trim(),
        'phone': '',
        'role': role,
        'active': true,
        'mustChangePassword': false,
        'restDay': Staff.normalizeRestDay(restDay),
        'source': 'self',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(empIdRef, {
        'empId': empId,
        'uid': user.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> _deleteAuthUser(User user) async {
    try {
      await user.delete();
    } catch (_) {
      // Best effort only. The office can remove an orphaned Auth user.
    }
  }
}

class RegistrationException implements Exception {
  const RegistrationException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Converts registration errors into short messages suitable for staff.
String registrationErrorMessage(Object error) {
  if (error is RegistrationException) {
    return error.message;
  }
  if (error is FirebaseAuthException) {
    switch (error.code) {
      case 'email-already-in-use':
        return 'This employee ID is already registered. Please sign in instead.';
      case 'invalid-email':
        return 'Employee ID is not valid. Please check it.';
      case 'weak-password':
        return 'Password is too weak. Use at least 6 characters.';
      case 'operation-not-allowed':
      case 'admin-restricted-operation':
        return 'Account creation is not enabled. Please contact the office.';
      case 'network-request-failed':
        return 'No internet connection. Please check your network.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again after some time.';
      default:
        return 'Account could not be created. Please try again.';
    }
  }
  if (error is FirebaseException) {
    switch (error.code) {
      case 'permission-denied':
        return 'Account could not be saved. Please update the app or contact the office.';
      case 'unavailable':
        return 'Could not save your account. Check your internet and try again.';
      default:
        return 'Account could not be saved. Please try again.';
    }
  }
  return 'Account could not be created. Please try again.';
}
