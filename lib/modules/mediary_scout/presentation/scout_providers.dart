import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/prefs_store.dart';
import '../../../core/storage/secure_store.dart';
import '../../../features/auth/presentation/auth_controller.dart';
import '../data/models/scout_activity.dart';
import '../data/models/scout_config.dart';
import '../data/models/scout_library_item.dart';
import '../data/models/scout_schedule.dart';
import '../data/scout_api_client.dart';
import '../data/scout_mock_client.dart';

typedef ScoutInstance = ({String url, String stack});

final _mockScoutsProvider = Provider((ref) => <String, ScoutMockClient>{});
final scoutClientProvider = FutureProvider.autoDispose
    .family<ScoutClient, ScoutInstance>((ref, instance) async {
  final node = ref.watch(authProvider);
  if (node?.isMock == true) {
    return ref
        .watch(_mockScoutsProvider)
        .putIfAbsent(instance.stack, ScoutMockClient.new);
  }
  final storage = ref.watch(secureStoreProvider);
  final scope = '${node?.id}:${instance.stack}:${instance.url}';
  var disposed = false;
  ScoutClient? client;
  ref.onDispose(() {
    disposed = true;
    client?.close();
  });
  final token =
      kIsWeb ? null : await storage.read(ScoutApiClient.tokenKey(scope));
  final api = ScoutApiClient(instance.url, storage, scope, token: token);
  if (disposed) {
    api.close();
  } else {
    client = api;
  }
  return api;
});

final scoutConfigProvider = FutureProvider.autoDispose
    .family<ScoutConfig, ScoutInstance>((ref, instance) async =>
        (await ref.watch(scoutClientProvider(instance).future)).config());

final scoutStorageProvider = StateProvider.autoDispose
    .family<String?, ScoutInstance>((ref, instance) => null);

final scoutLibraryProvider = FutureProvider.autoDispose
    .family<List<ScoutLibraryItem>, ScoutInstance>((ref, instance) async {
  final storage = ref.watch(scoutStorageProvider(instance));
  return (await ref.watch(scoutClientProvider(instance).future))
      .library(storage);
});

final scoutScheduleProvider = AsyncNotifierProvider.autoDispose.family<
    ScoutScheduleController,
    List<ScoutScheduleDay>,
    (ScoutInstance, DateTime)>(ScoutScheduleController.new);

class ScoutScheduleController extends AutoDisposeFamilyAsyncNotifier<
    List<ScoutScheduleDay>, (ScoutInstance, DateTime)> {
  int _generation = 0;

  @override
  Future<List<ScoutScheduleDay>> build((ScoutInstance, DateTime) key) async {
    ref.onDispose(() => _generation++);
    final (instance, start) = key;
    final storage = ref.watch(scoutStorageProvider(instance));
    final client = await ref.watch(scoutClientProvider(instance).future);
    return client.librarySchedule(start, storage);
  }

  Future<void> refresh() async {
    if (state.isLoading) return;
    final generation = ++_generation;
    final (instance, start) = arg;
    final storage = ref.read(scoutStorageProvider(instance));
    state =
        const AsyncLoading<List<ScoutScheduleDay>>().copyWithPrevious(state);
    final result = await AsyncValue.guard(() async {
      final client = await ref.read(scoutClientProvider(instance).future);
      return client.librarySchedule(start, storage, refresh: true);
    });
    if (generation == _generation) state = result;
  }
}

final scoutNotificationsProvider = FutureProvider.autoDispose
    .family<List<ScoutNotification>, ScoutInstance>((ref, instance) async =>
        (await ref.watch(scoutClientProvider(instance).future))
            .notifications());

final scoutBadgeProvider = FutureProvider.autoDispose
    .family<List<DateTime>, ScoutInstance>((ref, instance) async {
  final storage = ref.watch(scoutStorageProvider(instance));
  final client = await ref.watch(scoutClientProvider(instance).future);
  try {
    return await client.notificationMeta(storage);
  } catch (_) {
    final notes = await ref.watch(scoutNotificationsProvider(instance).future);
    return notes.map((item) => item.createdAt).whereType<DateTime>().toList();
  }
});

String scoutPreferenceKey(String node, ScoutInstance instance, String key) =>
    'scout:$node:${instance.stack}:${instance.url}:$key';

final scoutReadProvider = FutureProvider.autoDispose
    .family<DateTime?, ScoutInstance>((ref, instance) async {
  final node = ref.watch(authProvider)?.id ?? '';
  final timestamp = await ref
      .watch(prefsStoreProvider)
      .read(scoutPreferenceKey(node, instance, 'read'));
  return DateTime.tryParse(timestamp ?? '');
});

final scoutPosterAuthRevisionProvider =
    StateProvider.autoDispose.family<int, ScoutInstance>((ref, instance) => 0);

final scoutPosterPrefixProvider = FutureProvider.autoDispose
    .family<String, ScoutInstance>((ref, instance) async {
  final node = ref.watch(authProvider)?.id ?? '';
  return await ref
          .watch(prefsStoreProvider)
          .read(scoutPreferenceKey(node, instance, 'poster')) ??
      'https://image.tmdb.org/t/p/w342';
});
