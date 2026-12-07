import 'package:firebase_auth/firebase_auth.dart';

import '../../core/app_constants.dart';

class AuthRepository {
  AuthRepository(this._auth);

  final FirebaseAuth _auth;

  Stream<User?> authStateChanges() => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  /// Firebase Email/Password auth is used as a free, password-based login.
  /// The employee id is mapped to an internal, non-deliverable email address.
  static String emailForEmpId(String empId) {
    final normalized = normalizeEmpId(empId);
    if (normalized.isEmpty) {
      throw const AuthException('Employee ID is required.');
    }
    return '$normalized@${AppConstants.loginEmailDomain}';
  }

  static String normalizeEmpId(String empId) {
    return empId.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]'), '');
  }

  Future<UserCredential> signIn({
    required String empId,
    required String password,
  }) {
    if (password.isEmpty) {
      throw const AuthException('Password is required.');
    }
    return _auth.signInWithEmailAndPassword(
      email: emailForEmpId(empId),
      password: password,
    );
  }

  Future<void> changePassword(String newPassword) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthException('You are not signed in.');
    }
    await user.updatePassword(newPassword);
  }

  Future<void> signOut() => _auth.signOut();
}

class AuthException implements Exception {
  const AuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// True when sign-in failed because the credentials themselves were
/// rejected (wrong password / unknown account), as opposed to a network
/// or unavailable-service problem.
bool isCredentialError(Object error) {
  if (error is FirebaseAuthException) {
    return const {
      'wrong-password',
      'invalid-credential',
      'user-not-found',
      'invalid-email',
    }.contains(error.code);
  }
  return false;
}

/// Converts Firebase auth errors into short, staff-friendly messages.
String authErrorMessage(Object error) {
  if (error is AuthException) {
    return error.message;
  }
  if (error is FirebaseAuthException) {
    switch (error.code) {
      case 'invalid-email':
        return 'Employee ID is not valid. Please check it.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Employee ID or password is incorrect.';
      case 'user-disabled':
        return 'This account has been disabled. Please contact the office.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again after some time.';
      case 'network-request-failed':
        return 'No internet connection. Please check your network.';
      case 'weak-password':
        return 'Password is too weak. Use at least 6 characters.';
      case 'requires-recent-login':
        return 'Please sign in again before changing your password.';
      default:
        return 'Something went wrong. Please try again.';
    }
  }
  return 'Something went wrong. Please try again.';
}
