import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/network_exceptions.dart';
import '../../../../core/storage/prefs_store.dart';
import '../../../../core/storage/secure_store.dart';
import '../../../auth/presentation/auth_controller.dart';
import '../node_overview_client.dart';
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
  Uri? websocket,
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

typedef RegisteredPushChannel = ({
  Uri url,
  Uri websocket,
  String topics,
  String token,
  bool forwardConfigured,
  bool builtIn,
  Uri? publishUrl,
  String publishToken
});

RegisteredPushChannel? parseRegisteredPushChannel(Json data,
    {Uri? dockgeBase}) {
  if (data['enabled'] != true) return null;
  final url = webUri(jsonString(data['ntfyUrl']));
  final websocket = parsePushWebsocket(jsonString(data['wsUrl']));
  final topicNames = jsonList(data['topics']).whereType<String>().join(',');
  final topics = parseNtfyTopics(topicNames);
  final token = jsonString(data['token']);
  if (url == null ||
      websocket == null ||
      topics == null ||
      token.isEmpty ||
      url.host != websocket.host ||
      url.port !=
          (websocket.hasPort
              ? websocket.port
              : websocket.scheme == 'wss'
                  ? 443
                  : 80) ||
      (url.scheme == 'https' ? 'wss' : 'ws') != websocket.scheme ||
      websocket.pathSegments.length < 2 ||
      websocket.pathSegments[websocket.pathSegments.length - 2] !=
          topics.join(',')) {
    throw const FormatException('Dockge 返回的推送通道无效。');
  }
  final builtIn = data['builtIn'] == true;
  final endpoint =
      builtIn && dockgeBase != null ? dockgeBase.replace(path: url.path) : url;
  final subscription = builtIn && dockgeBase != null
      ? endpoint.replace(
          scheme: endpoint.scheme == 'https' ? 'wss' : 'ws',
          path: websocket.path,
        )
      : websocket;
  return (
    url: endpoint,
    websocket: subscription,
    topics: topics.join(','),
    token: token,
    forwardConfigured: data['forwardConfigured'] == true,
    builtIn: builtIn,
    publishUrl: builtIn ? endpoint : webUri(jsonString(data['publishUrl'])),
    publishToken: jsonString(data['publishToken']),
  );
}

Uri? parsePushWebsocket(String value) {
  final uri = Uri.tryParse(value);
  return uri != null &&
          (uri.scheme == 'ws' || uri.scheme == 'wss') &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty &&
          !uri.hasQuery &&
          !uri.hasFragment &&
          uri.pathSegments.lastOrNull == 'ws'
      ? uri
      : null;
}

final registeredPushChannelProvider =
    FutureProvider.autoDispose<RegisteredPushChannel?>((ref) async {
  final node = ref.watch(authProvider);
  final client = ref.watch(nodeOverviewProvider);
  if (client is! RestNodeOverviewClient || client.token?.isNotEmpty != true) {
    return null;
  }
  final data = await client.registerPushChannel();
  return data == null
      ? null
      : parseRegisteredPushChannel(data,
          dockgeBase: webUri(node?.baseUrl ?? ''));
});

String activePushTokenKey(String nodeId) =>
    'dockdesk:ntfy:active-token:$nodeId';

final pushConnectionProvider = Provider<PushConnection?>((ref) {
  final node = ref.watch(authProvider);
  if (node == null || node.isMock) return null;
  final settings = ref.watch(pushSettingsProvider(node.id)).valueOrNull;
  if (settings == null) return null;
  final registration = ref.watch(registeredPushChannelProvider);
  final manual = webUri(settings.url);
  final registered = registration.valueOrNull;
  final automatic =
      registered?.builtIn == true || manual == null ? registered : null;
  if (registration.isLoading && automatic == null) {
    return null;
  }
  final detected = ref.watch(discoveredNtfyProvider);
  final url = automatic?.url ?? manual ?? detected;
  if (url == null) return null;
  return (
    nodeId: node.id,
    url: url,
    websocket: automatic?.websocket,
    topics: automatic?.topics ?? settings.topics.join(','),
    token: automatic?.token ?? settings.token,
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
