import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dockdesk/app.dart';
import 'package:dockdesk/core/module/bound_docker_app.dart';
import 'package:dockdesk/core/network/network_exceptions.dart';
import 'package:dockdesk/core/storage/secure_store.dart';
import 'package:dockdesk/features/auth/data/dockge_client.dart';
import 'package:dockdesk/features/auth/data/dockge_repository.dart';
import 'package:dockdesk/features/auth/data/lan_discovery.dart';
import 'package:dockdesk/features/auth/domain/server_node.dart';
import 'package:dockdesk/features/auth/presentation/auth_controller.dart';
import 'package:dockdesk/features/auth/presentation/login_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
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

  testWidgets('first login scans automatically and a result fills the host',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    var scans = 0;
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
      ],
      child: const MaterialApp(home: LoginPage()),
    ));
    await tester.pumpAndSettle();
    expect(scans, 1);
    final result = find.text('测试 NAS');
    final scrollable = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(result, 160, scrollable: scrollable);
    await tester.tap(result);
    await tester.pumpAndSettle();
    expect(find.text(_node.host), findsOneWidget);
    expect(find.text('5001'), findsOneWidget);
  });

  test('discovery validates the service and probes the Wi-Fi subnet in batches',
      () async {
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

class _Client implements DockgeClient {
  _Client(this.operations);
  final List<String> operations;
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
