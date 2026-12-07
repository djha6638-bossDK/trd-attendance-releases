import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_constants.dart';
import '../services/update_service.dart';
import 'cache_providers.dart';

final updateServiceProvider = Provider<UpdateService>(
  (ref) => UpdateService(ref.watch(keyValueStoreProvider)),
);

/// The latest GitHub release when it is newer than this build and has not
/// been dismissed by the user. Null means "no update to offer" (including
/// every offline/API failure, by design).
///
/// Invalidated on pull-to-refresh so the user can re-check on demand.
final updateCheckProvider = FutureProvider.autoDispose<UpdateReleaseInfo?>((
  ref,
) async {
  final service = ref.watch(updateServiceProvider);
  return service.checkForUpdate(AppConstants.appVersion);
});
