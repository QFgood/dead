import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/module/app_module_registry.dart';
import '../../../core/module/bound_docker_app.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../core/storage/prefs_store.dart';
import '../../../core/storage/secure_store.dart';
import '../data/dockge_client.dart';
import '../data/dockge_repository.dart';
import '../domain/server_node.dart';

final authProvider =
    NotifierProvider<AuthController, ServerNode?>(AuthController.new);
final recentNodesProvider = FutureProvider<List<ServerNode>>((ref) async {
  final prefs = ref.watch(prefsStoreProvider);
  return jsonList(await prefs.readJson('nodes'))
      .whereType<Map>()
      .map((node) => ServerNode.fromJson(jsonMap(node)))
      .where((node) => node.host.isNotEmpty)
      .toList();
});

final stacksProvider = StateProvider<List<BoundDockerApp>>((ref) => const []);
final nodeSessionTokenProvider =
    StateProvider<({String nodeId, String token})?>((ref) => null);
final transportProvider = StateProvider<String>((ref) => '');
final syncBusyProvider = StateProvider<bool>((ref) => false);
final syncErrorProvider = StateProvider<String?>((ref) => null);

final themeModeProvider =
    AsyncNotifierProvider<ThemeController, ThemeMode>(ThemeController.new);

class ThemeController extends AsyncNotifier<ThemeMode> {
  @override
  Future<ThemeMode> build() async {
    final name = await ref.watch(prefsStoreProvider).read('theme');
    return ThemeMode.values.firstWhere((mode) => mode.name == name,
        orElse: () => ThemeMode.system);
  }

  Future<void> select(ThemeMode mode) async {
    state = AsyncData(mode);
    await ref.read(prefsStoreProvider).write('theme', mode.name);
  }
}

class AuthController extends Notifier<ServerNode?> {
  DockgeClient? _client;
  List<BoundDockerApp> _raw = const [];
  bool _connecting = false;
  int _bindingRevision = 0;

  @override
  ServerNode? build() {
    ref.onDispose(() => _client?.close());
    return null;
  }

  String _key(ServerNode node) => 'dockge:${node.id}';
  String _bindingKey(ServerNode node, String stack) => 'app:${node.id}:$stack';

  Future<void> connect(ServerNode node,
      {String? password, String? totp}) async {
    if (_connecting || ref.read(syncBusyProvider)) return;
    _connecting = true;
    DockgeClient? pending;
    try {
      final secure = ref.read(secureStoreProvider);
      final saved = !node.isMock && password == null
          ? await secure.read(_key(node))
          : null;
      if (!node.isMock && password == null && saved == null) {
        throw const NetworkException('请重新输入密码。', status: 401);
      }
      final (client, token, apps) = await ref
          .read(dockgeRepositoryProvider)
          .connect(node, password: password, totp: totp, token: saved);
      pending = client;
      final bound = await _bind(node, apps);
      final prefs = ref.read(prefsStoreProvider);
      if (!node.isMock) {
        await secure.write(_key(node), token);
        final recent = await ref.read(recentNodesProvider.future);
        await prefs.writeJson('nodes', [
          node.toJson(),
          for (final old in recent)
            if (old.id != node.id) old.toJson()
        ]);
        ref.invalidate(recentNodesProvider);
      }
      _client?.close();
      _client = client;
      pending = null;
      _raw = apps;
      ref.read(stacksProvider.notifier).state = bound;
      ref.read(transportProvider.notifier).state = client.transport;
      ref.read(nodeSessionTokenProvider.notifier).state =
          node.isMock ? null : (nodeId: node.id, token: token);
      ref.read(syncErrorProvider.notifier).state = null;
      state = node;
    } finally {
      pending?.close();
      _connecting = false;
    }
  }

  Future<List<BoundDockerApp>> _bind(ServerNode node, List<BoundDockerApp> apps,
      {Map<String, String?> detectedModules = const {}}) async {
    final bound = await Future.wait(apps.map((app) => _bindApp(node, app,
        previouslyDetected: detectedModules[app.stackName])));
    return List.unmodifiable(bound);
  }

  Future<BoundDockerApp> _bindApp(ServerNode node, BoundDockerApp app,
      {Json? override, String? previouslyDetected}) async {
    final registry = ref.read(appModuleRegistryProvider);
    final saved = override ??
        jsonMap(await ref
            .read(prefsStoreProvider)
            .readJson(_bindingKey(node, app.stackName)));
    final assigned = jsonString(saved['module']);
    final rawPort = jsonInt(saved['port']);
    final port =
        rawPort != null && rawPort > 0 && rawPort <= 65535 ? rawPort : null;
    final url = webUri(jsonString(saved['url']));
    var module = assigned == 'generic'
        ? null
        : registry.match(app.copyWith(matchedModuleId: assigned)) ??
            registry.byId(previouslyDetected);
    var candidate = app.resolveEndpoint(
      preferredContainerPorts: module?.preferredContainerPorts ?? const [],
      preferredServices: module?.preferredServices ?? const [],
      manualPort: port,
      manualUrl: url,
    );
    if (module == null &&
        assigned != 'generic' &&
        !node.isMock &&
        app.status == DockerStackStatus.running) {
      for (final possible in registry.modules) {
        final endpoint = app.resolveEndpoint(
          preferredContainerPorts: possible.preferredContainerPorts,
          preferredServices: possible.preferredServices,
          manualPort: port,
          manualUrl: url,
        );
        if (endpoint.baseUrl != null && await possible.probe(endpoint)) {
          module = possible;
          candidate = endpoint;
          break;
        }
      }
    }
    return candidate.copyWith(
        matchedModuleId: module?.id,
        displayName: module?.displayName ?? app.displayName);
  }

  Future<BoundDockerApp?> saveBinding(BoundDockerApp app,
      {int? port, String? url, required String module}) async {
    final node = state;
    if (node == null) return null;
    final saved = {'port': port, 'url': url, 'module': module};
    await ref
        .read(prefsStoreProvider)
        .writeJson(_bindingKey(node, app.stackName), saved);
    if (state?.id != node.id) return null;
    _bindingRevision++;
    final raw =
        _raw.where((item) => item.stackName == app.stackName).firstOrNull;
    if (raw == null) return null;
    final updated = await _bindApp(node, raw,
        override: saved,
        previouslyDetected: module == 'auto' ? app.matchedModuleId : null);
    if (state?.id != node.id) return null;
    final stacks = ref.read(stacksProvider.notifier);
    stacks.state = List.unmodifiable(stacks.state
        .map((item) => item.stackName == updated.stackName ? updated : item));
    return updated;
  }

  Future<Json> bindingFor(BoundDockerApp app) async {
    final node = state;
    if (node == null) return {};
    return jsonMap(await ref
        .read(prefsStoreProvider)
        .readJson(_bindingKey(node, app.stackName)));
  }

  Future<void> sync({String? stack, StackAction? action}) async {
    final client = _client;
    final node = state;
    if (_connecting ||
        ref.read(syncBusyProvider) ||
        client == null ||
        node == null) {
      return;
    }
    ref.read(syncBusyProvider.notifier).state = true;
    try {
      if (action != null && stack != null) await client.control(stack, action);
      final raw = await client.sync();
      if (!identical(_client, client)) return;
      _raw = raw;
      int revision;
      List<BoundDockerApp> apps;
      do {
        revision = _bindingRevision;
        final detectedModules = {
          for (final app in ref.read(stacksProvider))
            app.stackName: app.matchedModuleId,
        };
        apps = await _bind(node, raw, detectedModules: detectedModules);
      } while (identical(_client, client) && revision != _bindingRevision);
      if (identical(_client, client)) {
        ref.read(stacksProvider.notifier).state = apps;
        ref.read(syncErrorProvider.notifier).state = null;
      }
    } catch (error) {
      if (action == null && identical(_client, client)) {
        ref.read(syncErrorProvider.notifier).state =
            NetworkException.describe(error);
      }
      rethrow;
    } finally {
      ref.read(syncBusyProvider.notifier).state = false;
    }
  }

  Future<void> logout() async {
    final node = state;
    _client?.close();
    _client = null;
    _raw = const [];
    ref.read(stacksProvider.notifier).state = const [];
    state = null;
    ref.read(nodeSessionTokenProvider.notifier).state = null;
    if (node != null && !node.isMock) {
      await ref.read(secureStoreProvider).delete(_key(node));
    }
  }
}
