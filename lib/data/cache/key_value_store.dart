import 'package:shared_preferences/shared_preferences.dart';

/// Minimal key/value storage used by [LocalCache].
///
/// Keeping this abstraction small makes the cache logic testable without
/// touching Android's platform channels.
abstract interface class KeyValueStore {
  Future<String?> getString(String key);

  Future<void> setString(String key, String value);

  Future<void> remove(String key);

  Future<Set<String>> keys();
}

/// Production store backed by Android SharedPreferences.
class SharedPreferencesStore implements KeyValueStore {
  SharedPreferencesStore(this._preferences);

  final SharedPreferences _preferences;

  @override
  Future<String?> getString(String key) async => _preferences.getString(key);

  @override
  Future<void> setString(String key, String value) async {
    await _preferences.setString(key, value);
  }

  @override
  Future<void> remove(String key) async {
    await _preferences.remove(key);
  }

  @override
  Future<Set<String>> keys() async => _preferences.getKeys();
}

/// In-memory fallback, used by tests and if SharedPreferences cannot start.
class InMemoryKeyValueStore implements KeyValueStore {
  InMemoryKeyValueStore([Map<String, String>? values]) : _values = {...?values};

  final Map<String, String> _values;

  @override
  Future<String?> getString(String key) async => _values[key];

  @override
  Future<void> setString(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    _values.remove(key);
  }

  @override
  Future<Set<String>> keys() async => _values.keys.toSet();
}
