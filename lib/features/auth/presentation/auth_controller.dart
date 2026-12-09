import 'dart:convert';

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

const _lastSessionKey = 'dockdesk:last-session';
typedef _SavedSession = ({
  ServerNode node,
  String? token,
  String? password,
  bool active
});

Future<_SavedSession?> _readLastSession(SecureStore secure) async {
  final value =
      await secure.read(_lastSessionKey).timeout(const Duration(seconds: 3));
  if (value == null) return null;
  final data = jsonMap(jsonDecode(value));
  final node = ServerNode.fromJson(jsonMap(data['node']));
  if (node.host.isEmpty ||
      node.isMock ||
      webUri(node.baseUrl) == null ||
      node.port < 1 ||
      node.port > 65535) {
    return null;
  }
  return (
    node: node,
    token: data['token'] is String ? data['token'] as String : null,
    password: data['password'] is String ? data['password'] as String : null,
    active: data['active'] == true,
  );
}

final lastLoginNodeProvider = FutureProvider<ServerNode?>((ref) async {
  final recent = ref.watch(recentNodesProvider.future);
  try {
    final session = await _readLastSession(ref.watch(secureStoreProvider));
    if (session != null) return session.node;
  } catch (_) {
    // Secure storage may be unavailable on this device.
  }
  return (await recent).firstOrNull;
});

final restoreSessionProvider = FutureProvider<void>((ref) async {
  await ref.read(authProvider.notifier).restore();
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
    return ThemeMode.values
        .firstWhere((mode) => mode.name == name, orElse: () => ThemeMode.dark);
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
  int _sessionRevision = 0;
  Future<void> _credentialWrites = Future.value();

  @override
  ServerNode? build() {
    ref.onDispose(() => _client?.close());
    return null;
  }

  String _key(ServerNode node) => 'dockge:${node.id}';
  String _bindingKey(ServerNode node, String stack) => 'app:${node.id}:$stack';

  Future<void> _writeCredentials(Future<void> Function() write) {
    final operation = _credentialWrites.then((_) => write());
    _credentialWrites = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> _saveSession(SecureStore secure, ServerNode node,
      {String? token, String? password, required bool active}) async {
    await secure.write(
        _lastSessionKey,
        jsonEncode({
          'node': node.toJson(),
          'active': active,
          if (token != null) 'token': token,
          if (password != null) 'password': password,
        }));
    ref.invalidate(lastLoginNodeProvider);
  }

  Future<void> restore() async {
    final revision = _sessionRevision;
    final secure = ref.read(secureStoreProvider);
    _SavedSession? saved;
    try {
      saved = await _readLastSession(secure);
      if (saved == null) {
        final node = (await ref.read(recentNodesProvider.future)).firstOrNull;
        if (node == null) return;
        final token = await secure.read(_key(node));
        if (token == null) return;
        saved = (node: node, token: token, password: null, active: true);
      }
    } catch (_) {
      return;
    }
    if (!saved.active || _connecting || revision != _sessionRevision) return;
    state ??= saved.node;
    try {
      await _connect(saved.node,
          token: saved.token, password: saved.password, preferToken: true);
    } catch (error) {
      if (revision != _sessionRevision) return;
      if (_authenticationFailure(error) || error is TwoFactorRequired) {
        await logout(failedNode: saved.node);
        return;
      }
      state = saved.node;
      ref.read(syncErrorProvider.notifier).state =
          NetworkException.describeRequest(error);
      if (saved.token != null) {
        ref.read(nodeSessionTokenProvider.notifier).state =
            (nodeId: saved.node.id, token: saved.token!);
      }
    }
  }

  bool _authenticationFailure(Object error) =>
      error is LanLoginUnavailable ||
      error is NetworkException && [401, 403].contains(error.status);

  Future<void> connect(ServerNode node,
      {String? password, String? totp}) async {
    await _connect(
        password == null
            ? node
            : node.copyWith(authMode: NodeAuthMode.password),
        password: password,
        totp: totp);
  }

  Future<void> connectLan(ServerNode node) =>
      _connect(node.copyWith(authMode: NodeAuthMode.lan));

  Future<void> _connect(ServerNode node,
      {String? password,
      String? totp,
      String? token,
      bool preferToken = false}) async {
    if (_connecting || ref.read(syncBusyProvider)) return;
    _connecting = true;
    final revision = _sessionRevision;
    DockgeClient? pending;
    try {
      final secure = ref.read(secureStoreProvider);
      final lan = node.authMode == NodeAuthMode.lan && !node.isMock;
      if (!node.isMock && !lan && password == null && token == null) {
        token = await secure.read(_key(node));
        if (token == null) {
          throw const NetworkException('请重新输入密码。', status: 401);
        }
      }
      final repository = ref.read(dockgeRepositoryProvider);
      Future<(ServerNode, DockgeClient, String, List<BoundDockerApp>)> open(
          String? jwt) async {
        if (lan && jwt == null) return repository.connectLan(node);
        final (client, issued, apps) = await repository.connect(node,
            password: password, totp: totp, token: jwt);
        return (node, client, issued, apps);
      }

      final (signedIn, client, jwt, apps) = await (() async {
        try {
          return await open(token);
        } catch (error) {
          if (!preferToken ||
              token == null ||
              (!lan && password == null) ||
              !_authenticationFailure(error)) {
            rethrow;
          }
          return open(null);
        }
      })();
      pending = client;
      if (revision != _sessionRevision) return;
      final bound = await _bind(signedIn, apps);
      if (revision != _sessionRevision) return;
      final prefs = ref.read(prefsStoreProvider);
      if (!signedIn.isMock) {
        final previous =
            !lan && password == null ? await _readLastSession(secure) : null;
        final recent = await ref.read(recentNodesProvider.future);
        await _writeCredentials(() async {
          if (revision != _sessionRevision) return;
          await secure.write(_key(signedIn), jwt);
          await _saveSession(secure, signedIn,
              token: jwt,
              password: password ??
                  (previous?.node.id == signedIn.id
                      ? previous?.password
                      : null),
              active: true);
        });
        if (revision != _sessionRevision) return;
        await prefs.writeJson('nodes', [
          signedIn.toJson(),
          for (final old in recent)
            if (old.id != signedIn.id) old.toJson()
        ]);
        ref.invalidate(recentNodesProvider);
      }
      if (revision != _sessionRevision) return;
      _client?.close();
      _client = client;
      pending = null;
      _raw = apps;
      ref.read(stacksProvider.notifier).state = bound;
      ref.read(transportProvider.notifier).state = client.transport;
      ref.read(nodeSessionTokenProvider.notifier).state =
          signedIn.isMock ? null : (nodeId: signedIn.id, token: jwt);
      ref.read(syncErrorProvider.notifier).state = null;
      state = signedIn;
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
      defaultHostPort: module?.defaultHostPort,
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
    if (_connecting || ref.read(syncBusyProvider) || node == null) return;
    if (client == null) {
      await restore();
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
      if (action == null &&
          identical(_client, client) &&
          !node.isMock &&
          _authenticationFailure(error)) {
        ref.read(syncBusyProvider.notifier).state = false;
        await restore();
        return;
      }
      if (action == null && identical(_client, client)) {
        ref.read(syncErrorProvider.notifier).state =
            NetworkException.describe(error);
      }
      rethrow;
    } finally {
      ref.read(syncBusyProvider.notifier).state = false;
    }
  }

  Future<void> logout({ServerNode? failedNode}) async {
    final node = failedNode ?? state;
    _sessionRevision++;
    _client?.close();
    _client = null;
    _raw = const [];
    ref.read(stacksProvider.notifier).state = const [];
    ref.read(transportProvider.notifier).state = '';
    state = null;
    ref.read(nodeSessionTokenProvider.notifier).state = null;
    if (node == null) return;
    final secure = ref.read(secureStoreProvider);
    await _writeCredentials(() async {
      final lastNode =
          node.isMock ? (await _readLastSession(secure))?.node : node;
      if (lastNode == null) return;
      await _saveSession(secure, lastNode, active: false);
      await secure.delete(_key(lastNode));
    });
  }
}
