import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dockdesk/app.dart';
import 'package:dockdesk/core/module/bound_docker_app.dart';
import 'package:dockdesk/core/network/network_exceptions.dart';
import 'package:dockdesk/core/storage/secure_store.dart';
import 'package:dockdesk/features/auth/data/dockge_client.dart';
import 'package:dockdesk/features/auth/data/dockge_repository.dart';
import 'package:dockdesk/features/auth/data/dockge_rest_client.dart';
import 'package:dockdesk/features/auth/data/lan_discovery.dart';
import 'package:dockdesk/features/auth/domain/server_node.dart';
import 'package:dockdesk/features/auth/presentation/auth_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _node = ServerNode(host: '192.168.8.33', port: 5001, username: 'admin');

void main() {
  test(
      'session resumes with its JWT, renews expired credentials, and honors logout',
      () async {
    SharedPreferences.setMockInitialValues({});
    final secure = _MemorySecureStore();
    final sessions = <String>[];
    final repo = DockgeRepository(rest: (_) => _Client(sessions));
    ProviderContainer coldStart() => ProviderContainer(overrides: [
          secureStoreProvider.overrideWithValue(secure),
          dockgeRepositoryProvider.overrideWithValue(repo),
        ]);

    final first = coldStart();
    await first.read(authProvider.notifier).connect(_node, password: 'fixture');
    expect(first.read(nodeSessionTokenProvider)?.token, 'jwt');
    first.dispose();
    expect(sessions, ['password:fixture']);

    final second = coldStart();
    await second.read(restoreSessionProvider.future);
    expect(second.read(authProvider)?.id, _node.id);
    expect(sessions, ['password:fixture', 'jwt:jwt']);
    second.dispose();

    final key =
        secure.values.keys.singleWhere((key) => key.endsWith('last-session'));
    final record = jsonMap(jsonDecode(secure.values[key]!));
    secure.values[key] = jsonEncode({...record, 'token': 'expired'});
    final third = coldStart();
    await third.read(restoreSessionProvider.future);
    expect(third.read(nodeSessionTokenProvider)?.token, 'jwt');
    expect(sessions,
        ['password:fixture', 'jwt:jwt', 'jwt:expired', 'password:fixture']);
    await third.read(authProvider.notifier).logout();
    third.dispose();

    final fourth = coldStart();
    addTearDown(fourth.dispose);
    await fourth.read(restoreSessionProvider.future);
    expect(fourth.read(authProvider), isNull);
    expect((await fourth.read(lastLoginNodeProvider.future))?.id, _node.id);
    expect(jsonMap(jsonDecode(secure.values[key]!)).keys,
        unorderedEquals(['node', 'active']));
  });

  testWidgets('cold startup renders the desktop from the saved session',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    SharedPreferences.setMockInitialValues({});
    final secure = _MemorySecureStore()
      ..values['dockdesk:last-session'] = jsonEncode({
        'node': _node.toJson(),
        'active': true,
        'token': 'jwt',
      });
    final operations = <String>[];
    await tester.pumpWidget(ProviderScope(
      overrides: [
        secureStoreProvider.overrideWithValue(secure),
        dockgeRepositoryProvider.overrideWithValue(
            DockgeRepository(rest: (_) => _Client(operations))),
      ],
      child: const DockDeskApp(),
    ));
    expect(find.text('登录并同步 Docker 项目'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('桌面'), findsOneWidget);
    expect(find.text('登录并同步 Docker 项目'), findsNothing);
    expect(operations, ['jwt:jwt']);
    debugDefaultTargetPlatformOverride = null;
  });

  test('saved LAN sessions renew an expired JWT without a password', () async {
    SharedPreferences.setMockInitialValues({});
    final secure = _MemorySecureStore();
    final operations = <String>[];
    final repo = DockgeRepository(rest: (_) => _Client(operations));
    ProviderContainer start() => ProviderContainer(overrides: [
          secureStoreProvider.overrideWithValue(secure),
          dockgeRepositoryProvider.overrideWithValue(repo),
        ]);

    final first = start();
    await first
        .read(authProvider.notifier)
        .connectLan(_node.copyWith(username: ''));
    expect(first.read(authProvider)?.username, 'admin');
    expect(first.read(authProvider)?.authMode, NodeAuthMode.lan);
    final key =
        secure.values.keys.singleWhere((key) => key.endsWith('last-session'));
    final record = jsonMap(jsonDecode(secure.values[key]!));
    expect(jsonMap(record['node'])['authMode'], 'lan');
    expect(record.containsKey('password'), isFalse);
    first.dispose();

    final renewed = start();
    addTearDown(renewed.dispose);
    secure.values[key] = jsonEncode({...record, 'token': 'expired'});
    await renewed.read(restoreSessionProvider.future);
    expect(renewed.read(authProvider)?.id, _node.id);
    expect(renewed.read(nodeSessionTokenProvider)?.token, 'lan-jwt');
    expect(operations, ['lan', 'jwt:expired', 'lan']);
  });

  test('REST LAN login uses the issued JWT for stack sync', () async {
    final dio = Dio(BaseOptions(baseUrl: _node.baseUrl));
    final paths = <String>[];
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      paths.add(options.path);
      final lan = options.path == '/api/auth/lan-login';
      if (!lan) expect(options.headers['Authorization'], 'Bearer test-jwt');
      handler.resolve(Response(
          requestOptions: options,
          statusCode: 200,
          data: lan
              ? {
                  'ok': true,
                  'authMode': 'lan',
                  'token': 'test-jwt',
                  'username': 'admin'
                }
              : {'ok': true, 'stacks': []}));
    }));
    final repo =
        DockgeRepository(rest: (node) => DockgeRestClient(node, dio: dio));
    final (node, client, jwt, stacks) = await repo.connectLan(_node);
    addTearDown(client.close);
    expect(paths, ['/api/auth/lan-login', '/api/stacks']);
    expect(node.authMode, NodeAuthMode.lan);
    expect(node.username, 'admin');
    expect(jwt, 'test-jwt');
    expect(stacks, isEmpty);
  });

  for (final status in [null, 403, 404]) {
    testWidgets('discovered LAN node starts login and handles status $status',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      var scans = 0;
      final operations = <String>[];
      final pending = Completer<void>();
      final discovery = LanDiscovery(
        wifiAddress: () async {
          scans++;
          return '192.168.8.4';
        },
        probe: (host, _) async =>
            host == _node.host ? ServerNode(host: host, name: '测试 NAS') : null,
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          secureStoreProvider.overrideWithValue(_MemorySecureStore()),
          lanDiscoveryProvider.overrideWithValue(discovery),
          dockgeRepositoryProvider.overrideWithValue(DockgeRepository(
              rest: (_) => _Client(operations,
                  lanStatus: status, pending: pending.future))),
        ],
        child: const DockDeskApp(),
      ));
      await tester.pumpAndSettle();
      expect(scans, 1);
      final result = find.text('测试 NAS');
      final scrollable = find
          .descendant(
              of: find.byType(ListView), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(result, 160, scrollable: scrollable);
      await tester.tap(result);
      await tester.pump();
      expect(operations, ['lan']);
      final row = find.ancestor(of: result, matching: find.byType(ListTile));
      expect(
          find.descendant(
              of: row, matching: find.byType(CircularProgressIndicator)),
          findsOneWidget);
      pending.complete();
      await tester.pumpAndSettle();
      if (status == null) {
        expect(find.text('桌面'), findsOneWidget);
      } else {
        expect(find.text(_node.host), findsOneWidget);
        expect(find.text('5001'), findsOneWidget);
        expect(find.textContaining('请填写此项'), findsWidgets);
        expect(find.textContaining('无法使用局域网免密登录'), findsOneWidget);
        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(2), 'admin');
        await tester.enterText(fields.at(3), 'fixture');
        final submit = find.text('登录并同步 Docker 项目');
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(operations, ['lan', 'password:fixture']);
        expect(find.text('桌面'), findsOneWidget);
      }
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('manual LAN address submits with empty credentials',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final operations = <String>[];
    await tester.pumpWidget(ProviderScope(
      overrides: [
        secureStoreProvider.overrideWithValue(_MemorySecureStore()),
        lanDiscoveryProvider
            .overrideWithValue(LanDiscovery(wifiAddress: () async => null)),
        dockgeRepositoryProvider.overrideWithValue(
            DockgeRepository(rest: (_) => _Client(operations))),
      ],
      child: const DockDeskApp(),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, _node.host);
    final submit = find.text('登录并同步 Docker 项目');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(operations, ['lan']);
    expect(find.text('桌面'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  test('discovery validates the service and probes the Wi-Fi subnet in batches',
      () async {
    expect(isLanAddress('::ffff:192.168.9.99'), isTrue);
    expect(isLanAddress('::ffff:8.8.8.8'), isFalse);
    expect(isLanAddress('fe80::1'), isTrue);
    expect(isLanAddress('169.254.1.1'), isFalse);
    expect(privateSubnet24('192.168.9.77'), '192.168.9');
    expect(privateSubnet24('172.31.10.7'), '172.31.10');
    expect(privateSubnet24('172.32.10.7'), isNull);
    expect(privateSubnet24('192.168.9.999'), isNull);
    expect(privateSubnet24('fe80::1'), isNull);
    expect(parseDiscoveredDockge('192.168.9.4', {'ok': true}), isNull);
    expect(
        parseDiscoveredDockge(
                '192.168.9.4', {'status': 'ok', 'service': 'dockge'},
                legacy: true)
            ?.port,
        5001);
    final hosts = <String>[];
    final results = <ServerNode>[];
    var active = 0;
    var maxActive = 0;
    final service = LanDiscovery(
      wifiAddress: () async => '192.168.9.77',
      probe: (host, _) async {
        active++;
        if (active > maxActive) maxActive = active;
        hosts.add(host);
        await Future<void>.delayed(Duration.zero);
        active--;
        return host.endsWith('.4')
            ? parseDiscoveredDockge(host, {
                'ok': true,
                'service': 'dockge-o0521',
                'name': 'NAS',
                'port': 5001,
              })
            : null;
      },
    );
    expect(await service.scan(CancelToken(), results.add), isTrue);
    expect(hosts.length, 254);
    expect(hosts.first, '192.168.9.1');
    expect(hosts.last, '192.168.9.254');
    expect(maxActive, 32);
    expect(results.single.baseUrl, 'http://192.168.9.4:5001');
    expect(results.single.label, 'NAS');
  });
}

class _MemorySecureStore extends SecureStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _Client implements DockgeClient, LanDockgeClient {
  _Client(this.operations, {this.lanStatus, this.pending});
  final List<String> operations;
  final int? lanStatus;
  final Future<void>? pending;

  @override
  Future<({String token, String username})> lanLogin() async {
    operations.add('lan');
    await pending;
    if (lanStatus case final code?) throw LanLoginUnavailable(status: code);
    return (token: 'lan-jwt', username: 'admin');
  }

  @override
  bool get supportsActions => false;
  @override
  String get transport => 'fixture';

  @override
  Future<String> login(String password, {String? totp}) async {
    operations.add('password:$password');
    return 'jwt';
  }

  @override
  Future<void> resume(String token) async {
    operations.add('jwt:$token');
    if (token == 'expired') {
      throw const NetworkException('expired', status: 401);
    }
  }

  @override
  Future<List<BoundDockerApp>> sync() async => const [];

  @override
  Future<void> control(String name, StackAction action) async {}

  @override
  void close() {}
}
