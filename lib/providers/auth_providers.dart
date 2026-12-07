import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/cache/cache_policy.dart';
import '../data/models/staff.dart';
import '../data/repositories/staff_repository.dart';
import '../services/credentials_store.dart';
import 'firebase_providers.dart';

/// Encrypted on-device store for remembered login credentials.
final credentialsStoreProvider = Provider<CredentialsStore>(
  (ref) => CredentialsStore(),
);

/// Loads the staff profile that belongs to the signed-in Firebase user.
/// A null value means the account is not linked to a staff record.
///
/// The profile is served from the local cache immediately. A stale profile is
/// refreshed in the background, so normal app opens do not wait for Firestore.
final currentStaffProvider = FutureProvider<Staff?>((ref) async {
  final user = await ref.watch(authStateProvider.future);
  if (user == null) {
    return null;
  }

  final repository = ref.watch(staffRepositoryProvider);
  final cached = await repository.readCached(user.uid);
  final cachedStaff = cached?.value;

  if (cached != null && cachedStaff != null) {
    if (cached.isStale(CachePolicy.staff)) {
      unawaited(_refreshInBackground(ref, repository, user.uid));
    }
    return cachedStaff;
  }

  return repository.fetchAndCache(user.uid);
});

Future<void> _refreshInBackground(
  Ref ref,
  StaffRepository repository,
  String uid,
) async {
  try {
    await repository.fetchAndCache(uid);
  } catch (error) {
    // Offline or a temporary failure: keep showing the cached profile.
    debugPrint('Background staff refresh failed: $error');
    return;
  }

  if (ref.mounted) {
    ref.invalidate(currentStaffProvider);
  }
}

final currentUserProvider = Provider(
  (ref) => ref.watch(authStateProvider).asData?.value,
);
