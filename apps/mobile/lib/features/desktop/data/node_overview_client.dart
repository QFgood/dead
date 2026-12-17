import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_factory.dart';
import '../../../core/network/network_exceptions.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/host_notice.dart';
import '../domain/system_stats.dart';

final nodeOverviewProvider = Provider.autoDispose<NodeOverviewClient?>((ref) {
  final node = ref.watch(authProvider);
  if (node == null) return null;
  if (node.isMock) return MockNodeOverviewClient();
  final session = ref.watch(nodeSessionTokenProvider);
  final client = RestNodeOverviewClient(DioFactory.create(node.baseUrl),
      token: session?.nodeId == node.id ? session?.token : null);
  ref.onDispose(client.close);
  return client;
});

abstract class NodeOverviewClient {
  List<SystemStats> get initialStats => const [];
  List<HostNotice> get localNotices => const [];

  /// A null result means the endpoint is unavailable on this node.
  Future<SystemStats?> systemStats();
  Future<List<HostNotice>?> notifications();
  Future<void> markRead(List<String> ids);
}

class RestNodeOverviewClient extends NodeOverviewClient {
  RestNodeOverviewClient(this._dio, {required this.token});
  final Dio _dio;
  final String? token;

  Options get _auth => Options(headers: {
        if (token != null) 'Authorization': 'Bearer $token',
      });

  String get _statsPath => '/api/system/stats';

  @override
  Future<SystemStats?> systemStats() async {
    final response = await _dio.get<dynamic>(_statsPath, options: _auth);
    if (_unsupported(response)) return null;
    _check(response);
    return SystemStats.fromJson(jsonMap(response.data));
  }

  @override
  Future<List<HostNotice>?> notifications() async {
    final response =
        await _dio.get<dynamic>('/api/notifications', options: _auth);
    if (_unsupported(response)) return null;
    _check(response);
    final payload = response.data;
    final map = jsonMap(payload);
    final items =
        payload is List ? payload : map['notifications'] ?? map['items'];
    if (items is! List) {
      throw const FormatException('Invalid notifications response');
    }
    return [
      for (final item in items)
        if (HostNotice.fromServer(jsonMap(item)) case final notice?) notice,
    ];
  }

  @override
  Future<void> markRead(List<String> ids) async {
    if (ids.isEmpty) return;
    final response = await _dio.post<dynamic>('/api/notifications/read',
        data: {'ids': ids}, options: _auth);
    if (!_unsupported(response)) _check(response);
  }

  Future<Json> suiteUpdate({String? target, bool local = false}) async {
    const path = '/api/system/suite-update';
    final response = target == null
        ? await _dio.get<dynamic>(path,
            queryParameters: {if (local) 'local': '1'}, options: _auth)
        : await _dio.post<dynamic>(path,
            data: {'target': target},
            options: _auth.copyWith(receiveTimeout: const Duration(minutes: 40)));
    if (_unsupported(response)) {
      throw const NetworkException('当前节点暂不支持服务端更新，请先升级 Dockge。');
    }
    final data = jsonMap(response.data);
    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300 || data.isEmpty) {
      throw NetworkException(jsonString(data['msg'], '服务端更新请求失败'),
          status: status);
    }
    return data;
  }

  Future<Json?> registerPushChannel() async {
    final response = await _dio.post<dynamic>(
        '/api/notifications/channel/register',
        options: _auth.copyWith(receiveTimeout: const Duration(seconds: 90)));
    if (_unsupported(response)) return null;
    return _pushResponse(response);
  }

  Future<String> testPushChannel() async {
    final response = await _dio.post<dynamic>('/api/notifications/channel/test',
        options: _auth.copyWith(receiveTimeout: const Duration(seconds: 90)));
    final result = _pushResponse(response);
    final id = jsonString(result['messageId']);
    if (result['historyStored'] != true || id.isEmpty) {
      throw const NetworkException('Dockge 尚未收到推送回调。');
    }
    return id;
  }

  Json _pushResponse(Response<dynamic> response) {
    final data = jsonMap(response.data);
    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300 || data['ok'] != true) {
      throw NetworkException(jsonString(data['msg'], '无法连接 Dockge 推送通道。'),
          status: status);
    }
    return data;
  }

  bool _unsupported(Response<dynamic> response) =>
      const [404, 405, 501].contains(response.statusCode) ||
      (response.data is String &&
          (response.data as String).trimLeft().startsWith('<'));

  void _check(Response<dynamic> response) {
    final status = response.statusCode ?? 0;
    if (status < 200 ||
        status >= 300 ||
        jsonMap(response.data)['ok'] == false) {
      throw NetworkException('暂时无法获取节点信息。', status: status);
    }
  }

  void close() => _dio.close(force: true);
}

class MockNodeOverviewClient extends NodeOverviewClient {
  MockNodeOverviewClient({DateTime? now}) : _now = now ?? DateTime.now();

  final DateTime _now;
  int _tick = SystemStats.historyLimit;

  @override
  List<SystemStats> get initialStats => List.generate(
        SystemStats.historyLimit,
        (index) => _sample(_tick - SystemStats.historyLimit + index),
      );

  @override
  List<HostNotice> get localNotices {
    final local = _now.toLocal();
    final today = DateTime(local.year, local.month, local.day);
    return [
      HostNotice(
          id: 'mock:cpu',
          source: 'system',
          title: 'CPU 负载已恢复',
          summary: '短时峰值达到 78%，CPU 占用率现已回落。',
          createdAt: _now.subtract(const Duration(minutes: 8))),
      HostNotice(
          id: 'mock:memory',
          source: 'system',
          title: '内存使用率提醒',
          summary: '昨晚内存占用超过 70%，系统已回收部分缓存。',
          createdAt: DateTime(today.year, today.month, today.day - 1, 20, 40)),
      HostNotice(
          id: 'mock:startup',
          source: 'system',
          title: 'Linux 节点已启动',
          summary: 'HomeLab-NAS 已上线，连接状态正常。',
          createdAt: DateTime(today.year, today.month, today.day - 3, 9, 15),
          read: true),
    ];
  }

  SystemStats _sample(int index) {
    final phase = index.toDouble();
    final cpu = 38 +
        13 * math.sin(phase * .36) +
        9 * math.cos(phase * .81) +
        21 * math.pow(math.sin(phase * .095), 8) +
        3 * math.sin(phase * 2.1);
    final mem = 58 +
        8 * math.sin(phase * .2) +
        3 * math.cos(phase * .51) +
        5 * math.pow(math.sin(phase * .112), 6);
    const total = 16 * 1024 * 1024 * 1024;
    return SystemStats(
        cpuPercent: cpu.clamp(0, 100).toDouble(),
        cpuCores: 8,
        loadAvg: cpu / 24,
        memoryPercent: mem,
        memoryUsedBytes: (total * mem / 100).round(),
        memoryTotalBytes: total,
        uptimeSeconds: 3 * 86400 + index * 3);
  }

  @override
  Future<SystemStats> systemStats() async => _sample(_tick++);

  @override
  Future<List<HostNotice>?> notifications() async => null;

  @override
  Future<void> markRead(List<String> ids) async {}
}
