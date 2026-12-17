import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dockdesk/core/module/app_module_registry.dart';
import 'package:dockdesk/core/module/bound_docker_app.dart';
import 'package:dockdesk/core/network/dio_factory.dart';
import 'package:dockdesk/core/network/network_exceptions.dart';
import 'package:dockdesk/features/auth/data/dockge_client.dart';
import 'package:dockdesk/features/auth/data/dockge_repository.dart';
import 'package:dockdesk/features/auth/data/dockge_rest_client.dart';
import 'package:dockdesk/features/auth/domain/server_node.dart';
import 'package:dockdesk/features/auth/presentation/auth_controller.dart';
import 'package:dockdesk/modules/mediary_scout/mediary_scout_module.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Docker bindings round-trip with IPv6 and own their lists', () {
    final links = ['http://[::1]:3000'];
    final app = BoundDockerApp(
        stackName: 'scout',
        displayName: 'Scout',
        host: '::1',
        port: 3000,
        urls: links);
    links.clear();
    expect(app.urls, hasLength(1));
    expect(() => app.urls.clear(), throwsUnsupportedError);
    expect(BoundDockerApp.fromJson(app.toJson()).baseUrl, 'http://[::1]:3000');
    expect(app.copyWith(port: null).port, isNull);
  });

  test(
      'Mock requires the demo OTP, syncs six stacks, and changes state on control',
      () async {
    final repository = DockgeRepository();
    await expectLater(repository.connect(ServerNode.demo, password: '2fa'),
        throwsA(isA<TwoFactorRequired>()));
    final (client, _, stacks) = await repository.connect(ServerNode.demo,
        password: '2fa', totp: '123456');
    expect(stacks, hasLength(6));
    final registry = AppModuleRegistry(const [MediaryScoutModule()]);
    expect(
        stacks.where((app) => registry.match(app) != null).single.port, 18080);
    final grafana = stacks.singleWhere((app) => app.stackName == 'grafana');
    expect(grafana.status, DockerStackStatus.exited);
    await client.control('grafana', StackAction.start);
    expect(
        (await client.sync())
            .singleWhere((app) => app.stackName == 'grafana')
            .status,
        DockerStackStatus.running);
  });

  test(
      'REST authenticates with the OTP, sends Bearer JWT, and keeps real port mappings',
      () async {
    const node = ServerNode(host: 'nas.local', username: 'operator');
    final dio = DioFactory.create(node.baseUrl);
    final requests = <RequestOptions>[];
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      requests.add(options);
      final json = options.path == '/api/auth/login'
          ? {
              if ((options.data as Map)['token'] == null)
                'tokenRequired': true
              else ...{'ok': true, 'token': 'fixture-jwt'},
            }
          : {
              'ok': true,
              'stacks': [
                {
                  'name': 'mediary-custom',
                  'status': 3,
                  'runningContainers': 2,
                  'urls': ['https://movies.example.test/scout/'],
                  'ports': [
                    {'hostPort': 3101},
                    {'hostPort': 3102},
                    {'hostPort': 53, 'protocol': 'udp'}
                  ]
                },
              ],
            };
      handler.resolve(
          Response(requestOptions: options, statusCode: 200, data: json));
    }));
    final repository = DockgeRepository(
        rest: (node) => DockgeRestClient(node, dio: dio),
        socket: (_) => throw StateError('REST must not downgrade on OTP'));
    await expectLater(repository.connect(node, password: 'fixture'),
        throwsA(isA<TwoFactorRequired>()));
    // A fresh Dio belongs to each connection attempt.
    expect(
        requests.first.data, {'username': 'operator', 'password': 'fixture'});
    final success = DioFactory.create(node.baseUrl);
    success.interceptors.addAll(dio.interceptors);
    final (client, token, apps) = await DockgeRepository(
      rest: (node) => DockgeRestClient(node, dio: success),
      socket: (_) =>
          throw StateError('REST must not downgrade after successful auth'),
    ).connect(node, password: 'fixture', totp: '123456');
    addTearDown(client.close);
    expect(token, 'fixture-jwt');
    expect(requests[1].data['token'], '123456');
    expect(requests.last.headers['Authorization'], 'Bearer fixture-jwt');
    expect(apps.single.baseUrl, 'http://nas.local:3101');
    expect(apps.single.ports.map((port) => port.hostPort), [3101, 3102, 53]);
    expect(apps.single.runningContainers, 2);
  });

  test('Dockge REST port contract drives Scout and persisted overrides',
      () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    const node = ServerNode(host: '192.168.1.10', username: 'operator');
    var published = 18080;
    Json mapping() => {
          'service': 'web',
          'hostPort': published,
          'containerPort': 3000,
          'protocol': 'tcp',
          'url': 'http://localhost:$published',
        };
    final dio = DioFactory.create(node.baseUrl);
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      final data = options.path == '/api/auth/login'
          ? {'ok': true, 'token': 'fixture-jwt', 'tokenRequired': false}
          : {
              'ok': true,
              'primaryHostname': '192.168.1.10',
              'stacks': [
                {
                  'name': 'custom-project',
                  'status': 3,
                  'runningContainers': 1,
                  'isManagedByDockge': false,
                  'urls': ['http://0.0.0.0:3333'],
                  'ports': [
                    {
                      'service': 'db',
                      'hostPort': 5433,
                      'containerPort': 5432,
                      'protocol': 'tcp',
                      'url': 'http://127.0.0.1:5433',
                    },
                    mapping(),
                  ],
                  'services': {'web': []},
                }
              ],
            };
      handler.resolve(
          Response(requestOptions: options, statusCode: 200, data: data));
    }));
    final store = await SharedPreferences.getInstance();
    await store.setString(
        'app:${node.id}:custom-project', '{"module":"mediary_scout"}');
    final container = ProviderContainer(overrides: [
      dockgeRepositoryProvider.overrideWithValue(
          DockgeRepository(rest: (node) => DockgeRestClient(node, dio: dio))),
    ]);
    addTearDown(container.dispose);
    final auth = container.read(authProvider.notifier);
    await auth.connect(node, password: 'fixture');
    BoundDockerApp bound() => container.read(stacksProvider).single;
    expect(bound().port, 18080);
    expect(bound().baseUrl, 'http://192.168.1.10:18080');
    expect(bound().ports.last.toJson(), mapping());
    expect(BoundDockerApp.fromJson(bound().toJson()).ports.last.toJson(),
        mapping());
    expect(bound().hasManualEndpoint, isFalse);

    published = 3004;
    await auth.sync();
    expect(bound().port, 3004);
    expect(bound().baseUrl, 'http://192.168.1.10:3004');
    expect(bound().ports.last.toJson(), mapping());
    expect(bound().hasManualEndpoint, isFalse);

    await auth.saveBinding(bound(), module: 'mediary_scout', port: 19100);
    expect(bound().baseUrl, 'http://192.168.1.10:19100');
    expect(bound().hasManualEndpoint, isTrue);
    published = 3005;
    await auth.sync();
    expect(bound().baseUrl, 'http://192.168.1.10:19100');

    await auth.saveBinding(bound(),
        module: 'mediary_scout', url: 'https://0.0.0.0:19443/scout/');
    expect(bound().baseUrl, 'https://192.168.1.10:19443/scout');
    await auth.saveBinding(bound(), module: 'mediary_scout');
    expect(bound().baseUrl, 'http://192.168.1.10:3005');
    expect(bound().hasManualEndpoint, isFalse);
  });

  test('Match a service when its container port changed, or keep it unset', () {
    const node = ServerNode(host: 'nas.local');
    const module = MediaryScoutModule();
    final app = decodeStack(node, {
      'name': 'scout',
      'ports': [
        {'hostPort': 8080, 'containerPort': 80, 'service': 'proxy'},
        {'hostPort': 8181, 'containerPort': 3001, 'service': 'web'},
      ],
    }).resolveEndpoint(
      preferredContainerPorts: module.preferredContainerPorts,
      preferredServices: module.preferredServices,
    );
    expect(app.baseUrl, 'http://nas.local:8181');
    final fromLink = decodeStack(node, {
      'name': 'scout',
      'urls': ['http://127.0.0.1:18086'],
    });
    expect(fromLink.port, 18086);
    expect(fromLink.baseUrl, 'http://nas.local:18086');
    final unbound = decodeStack(node, {'name': 'scout'});
    expect(unbound.port, isNull);
    expect(unbound.baseUrl, isNull);
  });

  test(
      'SPA fallback authenticates and syncs over the Dockge Socket.IO contract',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final node =
        ServerNode(host: '127.0.0.1', port: server.port, username: 'operator');
    final events = <String>[];
    server.listen((request) async {
      if (!WebSocketTransformer.isUpgradeRequest(request)) {
        request.response.headers.contentType = ContentType.html;
        request.response.write('<html>Dockge</html>');
        await request.response.close();
        return;
      }
      final socket = await WebSocketTransformer.upgrade(request);
      socket.add(
          '0{"sid":"fixture-eio","upgrades":[],"pingInterval":30000,"pingTimeout":20000,"maxPayload":1000000}');
      socket.listen((message) {
        final frame = message as String;
        if (frame.startsWith('40')) {
          socket.add('40{"sid":"fixture-sio"}');
          return;
        }
        final packet = RegExp(r'^42(\d+)(\[.*\])$').firstMatch(frame);
        if (packet == null) return;
        final args = jsonDecode(packet[2]!) as List;
        final event = args[0] == 'agent' ? args[2] : args[0];
        events.add(event as String);
        if (event == 'requestStackList') {
          socket.add('42${jsonEncode([
                'agent',
                'stackList',
                {
                  'endpoint': '',
                  'ok': true,
                  'stackList': {
                    'scout': {'name': 'scout', 'status': 3}
                  },
                }
              ])}');
        }
        final Json response = switch (event) {
          'login' => {'ok': true, 'token': 'socket-jwt'},
          'loginByToken' => {'ok': args[1] == 'socket-jwt'},
          'dashboard:stack' => {
              'ok': true,
              'runningContainers': 4,
              'links': [
                {'url': 'http://127.0.0.1:3000'}
              ]
            },
          'requestStackList' || 'restartStack' => {'ok': true},
          _ => {'ok': false},
        };
        socket.add('43${packet[1]}${jsonEncode([response])}');
      });
    });

    final repository = DockgeRepository();
    final (client, token, apps) =
        await repository.connect(node, password: 'fixture');
    addTearDown(client.close);
    expect(client.transport, 'Socket.IO');
    expect(token, 'socket-jwt');
    expect(apps.single.port, 3000);
    expect(apps.single.runningContainers, 4);
    await client.control('scout', StackAction.restart);
    final (resumed, _, _) = await repository.connect(node, token: token);
    addTearDown(resumed.close);
    expect(events, [
      'login',
      'requestStackList',
      'dashboard:stack',
      'restartStack',
      'loginByToken',
      'requestStackList',
      'dashboard:stack'
    ]);
  });

  test(
      'Network errors provide localised timeout, socket and certificate messages',
      () {
    expect(
        NetworkException.describe(TimeoutException('fixture')), contains('超时'));
    expect(NetworkException.describe(const SocketException('fixture')),
        contains('无法连接'));
    expect(NetworkException.describe(const HandshakeException('fixture')),
        contains('自签名证书'));
    final options = RequestOptions();
    expect(
        NetworkException.describe(DioException(
            requestOptions: options,
            response: Response(requestOptions: options, statusCode: 401))),
        contains('失效'));
  });
}
