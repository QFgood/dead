import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:io';

import 'package:flutter/foundation.dart' show ValueChanged;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/io.dart';

import '../../../../core/module/bound_docker_app.dart';
import '../../../../core/network/network_exceptions.dart';
import '../../domain/host_notice.dart';

const ntfyDefaultTopics = ['dockdesk', 'mediary-scout', 'uptime-kuma', 'system'];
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
  const NtfyMessage(this.id, this.topic, this.title, this.body, this.createdAt,
      {this.priority = 3, this.tags = const []});

  final int priority;
  final List<String> tags;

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
        DateTime.fromMillisecondsSinceEpoch(time * 1000, isUtc: true),
        priority: jsonInt(json['priority']) ?? 3,
        tags: jsonList(json['tags']).whereType<String>().toList());
  }

  String get key => 'ntfy:$topic:$id';

  HostNotice toNotice() {
    final source = RegExp(r'mediary|scout', caseSensitive: false).hasMatch(topic)
        ? 'mediary_scout'
        : HostNotice.normalizeSource(topic);
    return HostNotice(
      id: key,
      sourceId: topic,
      source: source,
      sourceName: source == 'uptime_kuma' ? 'Uptime Kuma' : null,
      level: switch (priority) {
        5 => 'error',
        4 => 'warning',
        <= 3 when tags.contains('green_circle') ||
            tags.contains('white_check_mark') => 'success',
        _ => 'info',
      },
      title: title,
      summary: body,
      createdAt: createdAt,
    );
  }

  Json toJson() => {
        'event': 'message',
        'id': id,
        'topic': topic,
        'title': title,
        'message': body,
        'priority': priority,
        'tags': tags,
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
    this.onTransportChanged,
    this.onDiagnostic,
    this.handshakeTimeout = const Duration(seconds: 5),
  });

  final Uri base;
  final Uri? websocket;
  final List<String> topics;
  final String? token;
  final Future<void> Function(NtfyMessage) onMessage;
  final ValueChanged<String?>? onTransportChanged;
  final ValueChanged<String>? onDiagnostic;
  final Duration handshakeTimeout;
  final _random = Random();
  IOWebSocketChannel? _socket;
  HttpClient? _http;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retry;
  Future<void> _deliveries = Future.value();
  bool _active = false;
  int _attempt = 0;
  int _generation = 0;
  String? _since;

  Map<String, String> get _headers => {
        if (token?.isNotEmpty ?? false) 'Authorization': 'Bearer $token',
      };

  Uri get _wsUrl => (websocket ?? ntfyWebSocketUrl(base, topics))
      .replace(queryParameters: {if (_since != null) 'since': _since});

  void start() {
    if (_active) return;
    _active = true;
    unawaited(_openWs());
  }

  bool _current(int generation) => _active && _generation == generation;

  void _report(String text) {
    final secret = token;
    onDiagnostic?.call(secret != null && secret.isNotEmpty
        ? text.replaceAll(secret, '[已隐藏]')
        : text);
  }

  void _connected(String transport) {
    _attempt = 0;
    _report('$transport 已连接');
    onTransportChanged?.call(transport);
  }

  Future<void> _openWs() async {
    if (!_active) return;
    final generation = ++_generation;
    final url = _wsUrl;
    _report('连接 WS · ${url.originForLog}');
    try {
      final socket = IOWebSocketChannel.connect(url,
          headers: _headers,
          connectTimeout: handshakeTimeout,
          pingInterval: const Duration(seconds: 25));
      _socket = socket;
      _subscription = socket.stream.listen((frame) {
        if (_current(generation) && frame is String) _handleFrame(frame);
      },
          onError: (Object error) => _failed(generation, 'WS', error),
          onDone: () => _failed(generation, 'WS',
              '连接关闭 (code=${socket.closeCode ?? "无"}, reason=${socket.closeReason ?? "无"})'),
          cancelOnError: true);
      await socket.ready.timeout(handshakeTimeout);
      if (_current(generation)) _connected('WS');
    } catch (error) {
      _failed(generation, 'WS', error);
    }
  }

  Future<void> _openSse() async {
    if (!_active) return;
    final generation = ++_generation;
    final ws = _wsUrl;
    final url = ws.replace(
        scheme: ws.scheme == 'wss' ? 'https' : 'http',
        pathSegments: [
          ...ws.pathSegments.take(ws.pathSegments.length - 1),
          'sse'
        ]);
    _report('连接 SSE · ${url.originForLog}');
    final http = HttpClient()..connectionTimeout = handshakeTimeout;
    _http = http;
    Future<HttpClientResponse> open() async {
      final request = await http.getUrl(url);
      request.followRedirects = false;
      _headers.forEach(request.headers.set);
      request.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
      return request.close();
    }

    try {
      final response = await open().timeout(handshakeTimeout);
      if (!_current(generation)) return;
      if (response.statusCode != 200) {
        throw NetworkException('SSE ${response.reasonPhrase}',
            status: response.statusCode);
      }
      if (response.headers.contentType?.mimeType != 'text/event-stream') {
        throw FormatException(
            'SSE Content-Type 无效 · ${response.headers.contentType}');
      }
      _connected('SSE');
      final data = StringBuffer();
      _subscription = response
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(const Duration(seconds: 65))
          .listen((line) {
        if (!_current(generation)) return;
        if (line.isEmpty) {
          if (data.isNotEmpty) _handleFrame(data.toString());
          data.clear();
        } else if (line.startsWith('data:')) {
          final value = line.substring(5);
          if (data.length + value.length > 65536) {
            _failed(generation, 'SSE', '事件超过 64 KiB');
            return;
          }
          data.writeln(value.startsWith(' ') ? value.substring(1) : value);
        }
      },
              onError: (Object error) => _failed(generation, 'SSE', error),
              onDone: () => _failed(generation, 'SSE', '连接关闭'),
              cancelOnError: true);
    } catch (error) {
      _failed(generation, 'SSE', error);
    }
  }

  void _handleFrame(String raw) {
    try {
      final message = NtfyMessage.parse(jsonDecode(raw));
      if (message == null || !topics.contains(message.topic)) return;
      _since = message.id;
      _deliveries = _deliveries.then((_) async {
        if (_active) await onMessage(message);
      }).catchError((Object error) {
        _report('系统通知提交失败 · ${pushErrorDetails(error)}');
      });
    } on FormatException {
      // A malformed frame must not break the subscription.
    }
  }

  void _failed(int generation, String transport, Object error) {
    if (!_current(generation)) return;
    _generation++;
    _report('$transport · ${pushErrorDetails(error)}');
    onTransportChanged?.call(null);
    _disconnect();
    if (transport == 'WS') {
      unawaited(_openSse());
      return;
    }
    final seconds = min(60, 1 << min(_attempt++, 6));
    _retry = Timer(
        Duration(milliseconds: seconds * 1000 + _random.nextInt(500)), _openWs);
  }

  void _disconnect() {
    final old = _subscription;
    final socket = _socket;
    _subscription = null;
    _socket = null;
    unawaited(old?.cancel());
    unawaited(socket?.sink.close().catchError((Object _) {}));
    _http?.close(force: true);
    _http = null;
  }

  Future<void> stop() async {
    _active = false;
    _generation++;
    _retry?.cancel();
    _retry = null;
    _disconnect();
    onTransportChanged?.call(null);
    await _deliveries;
  }
}

extension on Uri {
  String get originForLog =>
      replace(query: '', fragment: '').toString().split('?').first;
}

String pushErrorDetails(Object error) {
  if (error is NetworkException) return NetworkException.describeRequest(error);
  return '$error'.replaceAll(RegExp(r'([?&]auth=)[^&\s]+'), ' [认证参数已隐藏]');
}
