import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'data/cache/key_value_store.dart';
import 'data/cache/local_cache.dart';
import 'firebase_options.dart';
import 'providers/cache_providers.dart';
import 'providers/firebase_providers.dart';

/// Debug builds use the local Firebase Emulator Suite by default, so phone
/// verification / email-password auth can be tested without any billing.
/// Override with:
///   flutter run --dart-define=USE_FIREBASE_EMULATOR=false
const bool _useEmulator = bool.fromEnvironment(
  'USE_FIREBASE_EMULATOR',
  defaultValue: kDebugMode,
);

/// Android emulator reaches the host machine at 10.0.2.2. For a physical
/// device, pass the computer's LAN IP:
///   flutter run --dart-define=FIREBASE_EMULATOR_HOST=192.168.1.10
const String _emulatorHost = String.fromEnvironment(
  'FIREBASE_EMULATOR_HOST',
  defaultValue: '10.0.2.2',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  Object? initError;

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    if (_useEmulator) {
      await FirebaseAuth.instance.useAuthEmulator(_emulatorHost, 9099);
      FirebaseFirestore.instance.useFirestoreEmulator(_emulatorHost, 8080);
    }

    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );
  } catch (error, stackTrace) {
    initError = error;
    debugPrint('Firebase initialisation failed: $error');
    debugPrint('$stackTrace');
  }

  KeyValueStore keyValueStore = InMemoryKeyValueStore();
  try {
    final preferences = await SharedPreferences.getInstance();
    keyValueStore = SharedPreferencesStore(preferences);
    await LocalCache(keyValueStore).prune();
  } catch (error) {
    // The app still works with an in-memory cache if local storage is broken.
    debugPrint('Local cache initialisation failed: $error');
  }

  runApp(
    ProviderScope(
      overrides: [
        firebaseInitErrorProvider.overrideWithValue(initError),
        keyValueStoreProvider.overrideWithValue(keyValueStore),
      ],
      child: const KirAttendanceApp(),
    ),
  );
}
