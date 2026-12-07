import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/app_settings_repository.dart';
import '../data/repositories/attendance_repository.dart';
import '../data/repositories/attendance_request_repository.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/registration_repository.dart';
import '../data/repositories/staff_directory_repository.dart';
import '../data/repositories/staff_repository.dart';
import 'cache_providers.dart';

/// Set by `main()` when Firebase fails to initialise.
final firebaseInitErrorProvider = Provider<Object?>((ref) => null);

final firebaseAuthProvider = Provider<FirebaseAuth>(
  (ref) => FirebaseAuth.instance,
);

final firestoreProvider = Provider<FirebaseFirestore>(
  (ref) => FirebaseFirestore.instance,
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(firebaseAuthProvider)),
);

final staffDirectoryGatewayProvider = Provider<StaffDirectoryGateway>(
  (ref) => FirestoreStaffDirectoryGateway(ref.watch(firestoreProvider)),
);

final registrationRepositoryProvider = Provider<RegistrationRepository>(
  (ref) => RegistrationRepository(
    ref.watch(firebaseAuthProvider),
    ref.watch(firestoreProvider),
    directoryGateway: ref.watch(staffDirectoryGatewayProvider),
  ),
);

final staffRepositoryProvider = Provider<StaffRepository>(
  (ref) => StaffRepository(
    ref.watch(firestoreProvider),
    ref.watch(localCacheProvider),
  ),
);

final appSettingsRepositoryProvider = Provider<AppSettingsRepository>(
  (ref) => AppSettingsRepository(
    ref.watch(firestoreProvider),
    ref.watch(keyValueStoreProvider),
  ),
);

final attendanceRequestRepositoryProvider =
    Provider<AttendanceRequestRepository>(
      (ref) => AttendanceRequestRepository(
        ref.watch(firestoreProvider),
        ref.watch(keyValueStoreProvider),
      ),
    );

final attendanceRepositoryProvider = Provider<AttendanceRepository>(
  (ref) => AttendanceRepository(
    ref.watch(firestoreProvider),
    ref.watch(localCacheProvider),
    settingsLoader: () =>
        ref.read(appSettingsRepositoryProvider).getSettingsFreshOrCache(),
  ),
);

final authStateProvider = StreamProvider<User?>(
  (ref) => ref.watch(authRepositoryProvider).authStateChanges(),
);
