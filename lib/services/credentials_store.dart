import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Employee ID + password remembered on this device after a successful
/// sign-in or signup, so staff never have to retype (or remember) them.
class SavedCredentials {
  const SavedCredentials({required this.empId, required this.password});

  final String empId;

  /// Empty when only the employee ID is remembered (password was cleared
  /// after a failed sign-in, e.g. password changed by the office).
  final String password;
}

/// Persists login credentials in encrypted storage (Android Keystore-backed
/// via flutter_secure_storage). Failures are swallowed: remembering
/// credentials must never break signing in.
class CredentialsStore {
  CredentialsStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const String _empIdKey = 'login_emp_id';
  static const String _passwordKey = 'login_password';

  /// Ensures the automatic sign-in attempt happens at most once per app
  /// launch. Without this, signing out would immediately sign the user
  /// back in from the login screen in the same session.
  bool _autoLoginAttempted = false;

  /// Returns true exactly once per app launch.
  bool claimAutoLoginAttempt() {
    if (_autoLoginAttempted) {
      return false;
    }
    _autoLoginAttempted = true;
    return true;
  }

  Future<void> save({required String empId, required String password}) async {
    try {
      await _storage.write(key: _empIdKey, value: empId.trim());
      await _storage.write(key: _passwordKey, value: password);
    } catch (error) {
      debugPrint('Could not save login credentials: $error');
    }
  }

  Future<SavedCredentials?> load() async {
    try {
      final empId = await _storage.read(key: _empIdKey);
      if (empId == null || empId.isEmpty) {
        return null;
      }
      final password = await _storage.read(key: _passwordKey) ?? '';
      return SavedCredentials(empId: empId, password: password);
    } catch (error) {
      debugPrint('Could not load saved login credentials: $error');
      return null;
    }
  }

  /// Drops the saved password only (keeps the employee ID prefilled).
  /// Used when a saved password no longer works.
  Future<void> clearPassword() async {
    try {
      await _storage.delete(key: _passwordKey);
    } catch (_) {
      // Non-fatal.
    }
  }

  Future<void> clear() async {
    try {
      await _storage.delete(key: _empIdKey);
      await _storage.delete(key: _passwordKey);
    } catch (_) {
      // Non-fatal.
    }
  }
}
