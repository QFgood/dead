import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dockdesk/core/network/network_exceptions.dart';
import 'package:dockdesk/features/auth/data/dockge_client.dart';
import 'package:dockdesk/features/auth/domain/server_node.dart';
import 'package:dockdesk/features/desktop/data/host_notice_providers.dart';
import 'package:dockdesk/features/desktop/data/push/ntfy_realtime_service.dart';
import 'package:dockdesk/features/desktop/data/push/push_settings.dart';
import 'package:dockdesk/features/desktop/data/push/system_push.dart';
import 'package:dockdesk/features/desktop/domain/host_notice.dart';
import 'package:dockdesk/modules/mediary_scout/data/models/scout_config.dart';
import 'package:dockdesk/modules/mediary_scout/data/models/scout_library_item.dart';
import 'package:dockdesk/modules/mediary_scout/data/scout_poster.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Kuma aliases and severity survive inbox storage and history merge', () {
    expect(ntfyDefaultTopics, contains('uptime-kuma'));
    for (final topic in ['uptime-kuma', 'UPTIME_KUMA', 'Kuma']) {
      for (final (priority, tag, level) in [
        (5, 'red_circle', 'error'),
        (4, 'green_circle', 'warning'),
        (3, 'green_circle', 'success'),
        (2, 'white_check_mark', 'success'),
        (3, 'test_tube', 'info'),
      ]) {
        final event = NtfyMessage.parse({
          'event': 'message',
          'id': 'k1',
          'time': 1700000000,
          'topic': topic,
          'title': 'NAS',
          'message': 'Heartbeat',
          'priority': priority,
          'tags': [tag],
        })!;
        final local = NtfyMessage.parse(event.toJson())!.toNotice();
        expect(local.source, 'uptime_kuma');
        expect(local.sourceName, 'Uptime Kuma');
        expect(local.level, level);
        final remote = HostNotice.fromServer({
          'id': event.id,
          'source': topic,
          'sourceName': 'NAS monitoring',
          'title': event.title,
          'body': event.body,
          'createdAt': event.createdAt.toIso8601String(),
          'level': level,
        })!;
        expect(remote.source, 'uptime_kuma');
        expect(remote.level, level);
        final merged = mergeNtfyNotices([remote], [local]).single;
        expect(merged.id, local.id);
        expect(merged.sourceName, 'NAS monitoring');
        expect(merged.level, level);
      }
    }
  });

  test('TMDB path is proxied first and absolute AniList URLs stay unchanged',
      () {
    const base = 'https://scout.example/panel';
    final links = resolveScoutPoster('abc.jpg', base);
    expect(links.proxy.toString(),
        'https://scout.example/panel/api/tmdb-image?path=%2Fabc.jpg&size=w342');
    expect(links.direct.toString(), 'https://image.tmdb.org/t/p/w342/abc.jpg');
    expect(resolveScoutPoster('/../abc.jpg', base).proxy, isNull);
    const anilist = 'https://s4.anilist.co/file/poster.png';
    expect(resolveScoutPoster(anilist, base).direct.toString(), anilist);
    expect(resolveScoutPoster(anilist, base).proxy, isNull);
    expect(ScoutLibraryItem.fromJson({'posterPath': '/abc.jpg'}).posterPath,
        '/abc.jpg');
  });

  test('discovers the real ntfy published port and validates topic names', () {
    const node = ServerNode(host: '192.168.1.10');
    final ntfy = decodeStack(node, {
      'name': 'homelab-ntfy',
      'status': 3,
      'ports': [
        {'hostPort': 8122, 'containerPort': 9000, 'service': 'db'},
        {'hostPort': 17890, 'containerPort': 80, 'service': 'ntfy'},
      ],
    });
    expect(discoverNtfy([ntfy]).toString(), 'http://192.168.1.10:17890');
    expect(parseNtfyTopics('dockdesk, system, system'), ['dockdesk', 'system']);
    expect(parseNtfyTopics('topic/unsafe'), isNull);
    expect(
        ntfyWebSocketUrl(Uri.parse('https://host/prefix/'), ['ntfy', 'system'])
            .toString(),
        'wss://host/prefix/ntfy,system/ws');
  });

  test('uses registered websocket and retains separate publisher credentials',
      () {
    final payload = <String, dynamic>{
      'enabled': true,
      'ntfyUrl': 'http://nas.local',
      'wsUrl': 'ws://nas.local/push/dockdesk,system/ws',
      'topics': ['dockdesk', 'system'],
      'token': 'subscriber',
      'publishUrl': 'http://ntfy.internal:8080',
      'publishToken': 'publisher',
      'forwardConfigured': true,
    };
    final channel = parseRegisteredPushChannel(payload)!;
    expect(channel.websocket.path, '/push/dockdesk,system/ws');
    expect(channel.token, 'subscriber');
    expect(channel.publishToken, 'publisher');
    expect(channel.publishUrl?.host, 'ntfy.internal');
    expect(channel.forwardConfigured, isTrue);
    expect(
        () => parseRegisteredPushChannel(
            {...payload, 'wsUrl': 'ws://other.local/dockdesk,system/ws'}),
        throwsFormatException);
    final scout = ScoutConfig.fromJson({
      'push': {
        'ntfy': {'url': 'http://ntfy.internal:8080', 'token': '***'}
      }
    });
    expect(scout.ntfyUrl, 'http://ntfy.internal:8080');
    expect(scout.push, isEmpty);
  });

  test('keeps the authenticated HTTPS origin for built-in push', () {
    final channel = parseRegisteredPushChannel({
      'enabled': true,
      'builtIn': true,
      'ntfyUrl': 'http://dockge:5001/ntfy',
      'wsUrl': 'ws://dockge:5001/ntfy/dockdesk,system/ws',
      'topics': ['dockdesk', 'system'],
      'token': 'jwt',
      'publishToken': 'publisher',
    }, dockgeBase: Uri.parse('https://nas.example:8443'))!;
    expect(channel.builtIn, isTrue);
    expect(channel.websocket.toString(),
        'wss://nas.example:8443/ntfy/dockdesk,system/ws');
    expect(channel.publishUrl.toString(), 'https://nas.example:8443/ntfy');
  });

  test('WebSocket authorizes, ignores control frames and reconnects', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final connections = <HttpRequest>[];
    final sockets = <WebSocket>[];
    addTearDown(() async {
      for (final socket in sockets) {
        unawaited(socket.close());
      }
    });
    server.listen((request) async {
      if (request.uri.path.endsWith('/sse')) {
        request.response.statusCode = 404;
        await request.response.close();
        return;
      }
      connections.add(request);
      final ordinal = connections.length;
      final socket = await WebSocketTransformer.upgrade(request);
      sockets.add(socket);
      socket.add('{"event":"open"}');
      socket.add(jsonEncode({
        'event': 'message',
        'id': 'm$ordinal',
        'topic': 'system',
        'time': 1700000000,
        'message': 'hello',
      }));
      if (ordinal == 1) unawaited(socket.close());
    });
    final received = <NtfyMessage>[];
    final completed = Completer<void>();
    final service = NtfyRealtimeService(
      base: Uri.parse('http://127.0.0.1:${server.port}'),
      websocket: Uri.parse('ws://127.0.0.1:${server.port}/prefix/system/ws'),
      topics: const ['system'],
      token: 'fixture-token',
      onMessage: (message) async {
        received.add(message);
        if (received.length == 2) completed.complete();
      },
    );
    addTearDown(service.stop);
    service.start();
    await completed.future.timeout(const Duration(seconds: 8));
    expect(received.map((event) => event.id), ['m1', 'm2']);
    expect(received.first.title, 'system');
    expect(connections.first.uri.path, '/prefix/system/ws');
    expect(connections.first.headers.value('authorization'),
        'Bearer fixture-token');
    expect(connections.last.uri.queryParameters['since'], 'm1');
  });

  test('timed out WebSocket falls back to SSE and delivers the alert',
      () async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    const notifications =
        MethodChannel('dexterous.com/flutter/local_notifications');
    final pluginCalls = <MethodCall>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(notifications,
        (call) async {
      pluginCalls.add(call);
      return switch (call.method) {
        'initialize' || 'areNotificationsEnabled' => true,
        _ => null,
      };
    });
    addTearDown(() => binding.defaultBinaryMessenger
        .setMockMethodCallHandler(notifications, null));
    final push = SystemPush();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final requests = <String>[];
    final transports = <String?>[];
    final diagnostics = <String>[];
    final connected = Completer<void>();
    final delivered = Completer<NtfyMessage>();
    server.listen((request) async {
      requests.add(request.uri.path);
      if (request.uri.path.endsWith('/ws')) return;
      expect(request.headers.value('authorization'), 'Bearer private-token');
      expect(request.headers.value('accept'), 'text/event-stream');
      final response = request.response;
      response.headers.contentType =
          ContentType('text', 'event-stream', charset: 'utf-8');
      response.bufferOutput = false;
      response.write(': keepalive\n\n');
      await response.flush();
      await connected.future;
      response
          .write('data: {"event":"message","id":"sse-1","topic":"uptime-kuma",\n');
      response.write(
          'data: "time":1700000000,"title":"SSE alert","message":"hello"}\n\n');
      await response.flush();
    });
    final service = NtfyRealtimeService(
      base: Uri.parse('http://127.0.0.1:${server.port}/ntfy'),
      topics: const ['uptime-kuma'],
      token: 'private-token',
      handshakeTimeout: const Duration(milliseconds: 200),
      onTransportChanged: (transport) {
        transports.add(transport);
        if (transport == 'SSE') connected.complete();
      },
      onDiagnostic: diagnostics.add,
      onMessage: (message) async {
        try {
          await push.show('node', message);
          delivered.complete(message);
        } catch (error, stack) {
          delivered.completeError(error, stack);
        }
      },
    );
    addTearDown(service.stop);
    final alert = await HttpOverrides.runWithHttpOverrides(() {
      service.start();
      return delivered.future.timeout(const Duration(seconds: 5));
    }, _LoopbackHttpOverrides());
    expect(alert.toNotice().sourceName, 'Uptime Kuma');
    expect(alert.id, 'sse-1');
    expect(alert.title, 'SSE alert');
    final show = pluginCalls.singleWhere((call) => call.method == 'show');
    final android = jsonMap(jsonMap(show.arguments)['platformSpecifics']);
    expect(android['channelId'], 'dockdesk_heads_up_v2');
    expect(android['importance'], Importance.max.value);
    expect(android['playSound'], true);
    expect(android['enableVibration'], true);
    expect(requests, ['/ntfy/uptime-kuma/ws', '/ntfy/uptime-kuma/sse']);
    expect(transports, [null, 'SSE']);
    expect(diagnostics.join(' '), isNot(contains('private-token')));
  });

  test(
      'bridged events replace the matching inbox entry without changing its local ID',
      () {
    final event =
        NtfyMessage('m1', 'system', 'Linux', 'CPU warning', DateTime.utc(2026));
    final remote = HostNotice(
        id: 'server:1',
        remoteId: '1',
        source: 'system',
        sourceId: 'system',
        title: 'Linux',
        summary: 'CPU warning',
        createdAt: event.createdAt);
    final merged = mergeNtfyNotices([remote], [event.toNotice()]);
    expect(merged.single.id, event.key);
    expect(merged.single.remoteId, '1');
  });
}

class _LoopbackHttpOverrides extends HttpOverrides {}
