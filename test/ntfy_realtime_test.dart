import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dockdesk/features/auth/data/dockge_client.dart';
import 'package:dockdesk/features/auth/domain/server_node.dart';
import 'package:dockdesk/features/desktop/data/host_notice_providers.dart';
import 'package:dockdesk/features/desktop/data/push/ntfy_realtime_service.dart';
import 'package:dockdesk/features/desktop/data/push/push_settings.dart';
import 'package:dockdesk/features/desktop/domain/host_notice.dart';
import 'package:dockdesk/modules/mediary_scout/data/models/scout_config.dart';
import 'package:dockdesk/modules/mediary_scout/data/models/scout_library_item.dart';
import 'package:dockdesk/modules/mediary_scout/data/scout_poster.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
