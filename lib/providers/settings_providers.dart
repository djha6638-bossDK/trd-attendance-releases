import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/app_settings.dart';
import 'firebase_providers.dart';

/// Global app settings (admin attendance deadline). Fresh from Firestore
/// with the local cache as offline fallback; invalidated on pull-to-refresh
/// and after the admin changes the deadline.
final appSettingsProvider = FutureProvider.autoDispose<AppSettings>((
  ref,
) async {
  return ref.watch(appSettingsRepositoryProvider).getSettingsFreshOrCache();
});
