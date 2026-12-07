import 'package:flutter/material.dart';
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

/// Manual "Check for updates" action shared by the staff and admin drawers.
///
/// Unlike the silent background check, this always gives feedback: when a
/// newer release exists it clears any previous dismissal so the update
/// card shows at the top of the screen; when already latest (or the check
/// fails) it says so in a snackbar.
Future<void> checkForUpdatesNow(BuildContext context, WidgetRef ref) async {
  final service = ref.read(updateServiceProvider);
  final messenger = ScaffoldMessenger.of(context);
  final latest = await service.fetchLatestRelease();
  if (!context.mounted) {
    return;
  }
  if (latest == null) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Could not check for updates. Please try again.'),
      ),
    );
    return;
  }
  if (!UpdateReleaseInfo.isNewerThan(latest.version, AppConstants.appVersion)) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'You are on the latest version (${AppConstants.appVersion}).',
        ),
      ),
    );
    return;
  }
  await service.clearDismissal(latest.version);
  ref.invalidate(updateCheckProvider);
  if (context.mounted) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Update ${latest.version} is available — see the card above.',
        ),
      ),
    );
  }
}
