import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../../core/module/bound_docker_app.dart';
import '../../../core/network/network_exceptions.dart';
import '../domain/server_node.dart';
import 'dockge_client.dart';

class DockgeSocketClient implements DockgeClient {
  DockgeSocketClient(this.node)
      : _socket = io.io(
            node.baseUrl,
            io.OptionBuilder()
                .setTransports(['websocket'])
                .disableAutoConnect()
                .disableReconnection()
                .enableForceNew()
                .build());

  final ServerNode node;
  final io.Socket _socket;
  static const _timeout = Duration(seconds: 10);
  String? _token;

  @override
  bool get supportsActions => true;
  @override
  String get transport => 'Socket.IO';

  Future<bool> _connect() async {
    if (_socket.connected) return false;
    final connection = Completer<void>();
    void connected(dynamic _) {
      if (!connection.isCompleted) connection.complete();
    }

    void failed(dynamic _) {
      if (!connection.isCompleted) {
        connection
            .completeError(const NetworkException('无法建立 Dockge WebSocket 连接。'));
      }
    }

    _socket.on('connect', connected);
    _socket.on('connect_error', failed);
    try {
      _socket.connect();
      await connection.future.timeout(_timeout);
      return true;
    } finally {
      _socket.off('connect', connected);
      _socket.off('connect_error', failed);
    }
  }

  Future<Json> _emit(String event, Object data) async {
    try {
      final reply = await _socket
          .timeout(_timeout.inMilliseconds)
          .emitWithAckAsync(event, data);
      return jsonMap(reply);
    } catch (_) {
      throw TimeoutException('等待 Dockge 确认超时', _timeout);
    }
  }

  Future<Json> _agent(String event, [List<Object> args = const []]) =>
      _emit('agent', ['', event, ...args]);

  @override
  Future<String> login(String password, {String? totp}) async {
    await _connect();
    final reply = await _emit('login', {
      'username': node.username,
      'password': password,
      if (totp != null && totp.isNotEmpty) 'token': totp
    });
    final token = readDockgeToken(reply);
    _token = token;
    return token;
  }

  @override
  Future<void> resume(String token) async {
    await _connect();
    await _authorize(token);
  }

  Future<void> _authorize(String token) async {
    final reply = await _emit('loginByToken', token);
    if (reply['ok'] != true) {
      throw const NetworkException('节点登录已失效，请重新登录。', status: 401);
    }
    _token = token;
  }

  Future<void> _ensureSession() async {
    if (await _connect()) {
      final token = _token;
      if (token == null) throw const NetworkException('请先登录节点。', status: 401);
      await _authorize(token);
    }
  }

  @override
  Future<List<BoundDockerApp>> sync() async {
    await _ensureSession();
    final response = Completer<Json>();
    void onAgent(dynamic args) {
      if (args is List &&
          args.length >= 2 &&
          args[0] == 'stackList' &&
          jsonString(jsonMap(args[1])['endpoint']).isEmpty &&
          !response.isCompleted) {
        response.complete(jsonMap(jsonMap(args[1])['stackList']));
      }
    }

    _socket.on('agent', onAgent);
    try {
      final ack = await _agent('requestStackList');
      if (ack['ok'] != true) throw const NetworkException('获取 Stack 列表失败。');
      final stacks = await response.future.timeout(_timeout);
      return await Future.wait(stacks.entries.map((entry) async {
        final stack = {...jsonMap(entry.value), 'name': entry.key};
        Json details;
        try {
          details = await _agent('dashboard:stack', [entry.key]);
        } on TimeoutException {
          details = {};
        }
        return decodeStack(node, stack, details: details);
      }));
    } finally {
      _socket.off('agent', onAgent);
    }
  }

  @override
  Future<void> control(String name, StackAction action) async {
    await _ensureSession();
    final reply = await _agent('${action.name}Stack', [name]);
    if (reply['ok'] != true) {
      throw NetworkException('${action.label}失败，请检查 Stack 状态和节点权限。');
    }
  }

  @override
  void close() => _socket.dispose();
}
