import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show ValueChanged;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/io.dart';

import '../../../../core/module/bound_docker_app.dart';
import '../../../../core/network/network_exceptions.dart';
import '../../domain/host_notice.dart';

const ntfyDefaultTopics = ['dockdesk', 'mediary-scout', 'system'];
final _topicName = RegExp(r'^[-_A-Za-z0-9]{1,64}$');
final _ntfyName = RegExp(r'(^|[^a-z\d])ntfy([^a-z\d]|$)', caseSensitive: false);

List<String>? parseNtfyTopics(String input) {
  final topics = input.split(',').map((part) => part.trim()).toSet().toList();
  return topics.length <= 150 && topics.every(_topicName.hasMatch)
      ? topics
      : null;
}

Uri? discoverNtfy(Iterable<BoundDockerApp> stacks) {
  for (final stack in stacks) {
    final isNtfy = _ntfyName.hasMatch(stack.stackName) ||
        stack.ports.any((port) => _ntfyName.hasMatch(port.service)) ||
        stack.urls.any(_ntfyName.hasMatch);
    if (!isNtfy || stack.status == DockerStackStatus.exited) continue;
    final servicePorts = stack.ports
        .where((port) =>
            port.protocol == 'tcp' && _ntfyName.hasMatch(port.service))
        .toList();
    final candidate =
        servicePorts.isEmpty ? stack : stack.copyWith(ports: servicePorts);
    final endpoint = candidate.resolveEndpoint(
        preferredContainerPorts: const [80, 443],
        preferredServices: const ['ntfy']);
    final url = webUri(endpoint.baseUrl ?? '');
    if (url != null) return url;
  }
  return null;
}

Uri ntfyWebSocketUrl(Uri base, List<String> topics, {String? since}) => Uri(
    scheme: base.scheme == 'https' ? 'wss' : 'ws',
    host: base.host,
    port: base.hasPort ? base.port : null,
    path:
        '${base.path.replaceFirst(RegExp(r'/+$'), '')}/${topics.join(',')}/ws',
    queryParameters: since == null ? null : {'since': since});

class NtfyMessage {
  const NtfyMessage(this.id, this.topic, this.title, this.body, this.createdAt);

  final String id, topic, title, body;
  final DateTime createdAt;

  static NtfyMessage? parse(Object? raw) {
    final json = jsonMap(raw);
    final id = jsonString(json['id']);
    final topic = jsonString(json['topic']);
    final time = jsonInt(json['time']);
    if (json['event'] != 'message' ||
        id.isEmpty ||
        !_topicName.hasMatch(topic) ||
        time == null ||
        time < 0 ||
        time > 8640000000000) {
      return null;
    }
    final title = jsonString(json['title']).trim();
    return NtfyMessage(
        id,
        topic,
        title.isEmpty ? topic : title,
        jsonString(json['message']),
        DateTime.fromMillisecondsSinceEpoch(time * 1000, isUtc: true));
  }

  String get key => 'ntfy:$topic:$id';

  HostNotice toNotice() => HostNotice(
      id: key,
      sourceId: topic,
      source: RegExp(r'mediary|scout', caseSensitive: false).hasMatch(topic)
          ? 'mediary_scout'
          : topic,
      title: title,
      summary: body,
      createdAt: createdAt);

  Json toJson() => {
        'event': 'message',
        'id': id,
        'topic': topic,
        'title': title,
        'message': body,
        'time': createdAt.millisecondsSinceEpoch ~/ 1000,
      };
}

class NtfyInbox {
  late final _prefs = SharedPreferencesAsync();
  String _key(String nodeId) => 'dockdesk:ntfy:inbox:$nodeId';

  Future<List<NtfyMessage>> load(String nodeId) async {
    final items = await _prefs.getStringList(_key(nodeId)) ?? const [];
    return items
        .map((item) {
          try {
            return NtfyMessage.parse(jsonDecode(item));
          } on FormatException {
            return null;
          }
        })
        .whereType<NtfyMessage>()
        .toList();
  }

  Future<bool> add(String nodeId, NtfyMessage message) async {
    final items = await load(nodeId);
    if (items.any((item) => item.key == message.key)) return false;
    await _prefs.setStringList(
        _key(nodeId),
        [message, ...items.take(99)]
            .map((item) => jsonEncode(item.toJson()))
            .toList());
    return true;
  }
}

class NtfyRealtimeService {
  NtfyRealtimeService({
    required this.base,
    required this.topics,
    required this.token,
    required this.onMessage,
    this.websocket,
    this.onConnectionChanged,
  });

  final Uri base;
  final Uri? websocket;
  final List<String> topics;
  final String? token;
  final Future<void> Function(NtfyMessage) onMessage;
  final ValueChanged<bool>? onConnectionChanged;
  final _random = Random();
  IOWebSocketChannel? _socket;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retry;
  Future<void> _deliveries = Future.value();
  bool _active = false;
  int _attempt = 0;
  String? _since;

  void start() {
    if (_active) return;
    _active = true;
    _open();
  }

  void _open() {
    if (!_active) return;
    final socket = IOWebSocketChannel.connect(
        websocket?.replace(
                queryParameters: _since == null ? null : {'since': _since}) ??
            ntfyWebSocketUrl(base, topics, since: _since),
        headers: {
          if (token?.isNotEmpty ?? false) 'Authorization': 'Bearer $token'
        },
        connectTimeout: const Duration(seconds: 10),
        pingInterval: const Duration(seconds: 25));
    _socket = socket;
    // Subscribe before the handshake resolves so both stream and ready errors are handled.
    _subscription = socket.stream.listen((frame) {
      if (!_active || !identical(_socket, socket) || frame is! String) return;
      try {
        final event = jsonDecode(frame);
        if (jsonMap(event)['event'] == 'open') {
          _attempt = 0;
          onConnectionChanged?.call(true);
        }
        final message = NtfyMessage.parse(event);
        if (message == null || !topics.contains(message.topic)) return;
        _since = message.id;
        _deliveries = _deliveries.then((_) async {
          if (_active) await onMessage(message);
        }).catchError((Object _) {});
      } on FormatException {
        // Ignore malformed frames and retain the active subscription.
      }
    },
        onError: (Object _) => _reconnect(socket),
        onDone: () => _reconnect(socket),
        cancelOnError: true);
    unawaited(socket.ready.catchError((Object _) {
      _reconnect(socket);
    }));
  }

  void _reconnect(IOWebSocketChannel socket) {
    if (!_active || !identical(_socket, socket)) return;
    _socket = null;
    onConnectionChanged?.call(false);
    unawaited(_subscription?.cancel());
    _subscription = null;
    unawaited(socket.sink.close().catchError((Object _) {}));
    final seconds = min(60, 1 << min(_attempt++, 6));
    _retry = Timer(
        Duration(milliseconds: seconds * 1000 + _random.nextInt(500)), _open);
  }

  Future<void> stop() async {
    _active = false;
    onConnectionChanged?.call(false);
    _retry?.cancel();
    _retry = null;
    final socket = _socket;
    _socket = null;
    await _subscription?.cancel();
    _subscription = null;
    unawaited(socket?.sink.close().catchError((Object _) {}));
    await _deliveries;
  }
}
