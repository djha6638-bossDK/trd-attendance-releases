import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/cache/key_value_store.dart';
import '../data/cache/local_cache.dart';

/// Replaced in `main()` with the SharedPreferences-backed store.
///
/// The in-memory default keeps widget tests and any pre-initialisation access
/// working; production always overrides it.
final keyValueStoreProvider = Provider<KeyValueStore>(
  (ref) => InMemoryKeyValueStore(),
);

final localCacheProvider = Provider<LocalCache>(
  (ref) => LocalCache(ref.watch(keyValueStoreProvider)),
);
