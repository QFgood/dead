import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/network_exceptions.dart';
import '../../../../core/storage/prefs_store.dart';
import '../../../../core/storage/secure_store.dart';
import '../../../auth/presentation/auth_controller.dart';
import 'ntfy_realtime_service.dart';

typedef PushSettings = ({
  String url,
  List<String> topics,
  String token,
  bool background
});
typedef PushConnection = ({
  String nodeId,
  Uri url,
  String topics,
  String token,
  bool background
});

String pushTokenKey(String nodeId) => 'dockdesk:ntfy:token:$nodeId';
String _settingsKey(String nodeId) => 'dockdesk:ntfy:settings:$nodeId';

final pushSettingsProvider =
    FutureProvider.family<PushSettings, String>((ref, id) async {
  final prefs = ref.watch(prefsStoreProvider);
  final secure = ref.watch(secureStoreProvider);
  final json = jsonMap(await prefs.readJson(_settingsKey(id)));
  final token = await secure.read(pushTokenKey(id));
  return (
    url: jsonString(json['url']),
    topics: parseNtfyTopics(jsonString(json['topics'])) ?? ntfyDefaultTopics,
    token: token ?? '',
    background: json['background'] == true,
  );
});

final pushConnectionProvider = Provider<PushConnection?>((ref) {
  final node = ref.watch(authProvider);
  if (node == null || node.isMock) return null;
  final settings = ref.watch(pushSettingsProvider(node.id)).valueOrNull;
  if (settings == null) return null;
  final detected = ref.watch(discoveredNtfyProvider);
  final url = webUri(settings.url) ?? detected;
  if (url == null) return null;
  return (
    nodeId: node.id,
    url: url,
    topics: settings.topics.join(','),
    token: settings.token,
    background: settings.background
  );
});

final discoveredNtfyProvider =
    Provider((ref) => discoverNtfy(ref.watch(stacksProvider)));

Future<void> savePushSettings(
    WidgetRef ref, String id, PushSettings settings) async {
  final secure = ref.read(secureStoreProvider);
  final prefs = ref.read(prefsStoreProvider);
  if (settings.token.isEmpty) {
    await secure.delete(pushTokenKey(id));
  } else {
    await secure.write(pushTokenKey(id), settings.token);
  }
  await prefs.writeJson(_settingsKey(id), {
    'url': settings.url,
    'topics': settings.topics.join(','),
    'background': settings.background,
  });
}
