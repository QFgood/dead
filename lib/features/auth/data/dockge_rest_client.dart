import 'package:dio/dio.dart';

import '../../../core/module/bound_docker_app.dart';
import '../../../core/network/dio_factory.dart';
import '../../../core/network/network_exceptions.dart';
import '../domain/server_node.dart';
import 'dockge_client.dart';

class DockgeRestClient implements DockgeClient, LanDockgeClient {
  DockgeRestClient(this.node, {Dio? dio})
      : _dio = dio ?? DioFactory.create(node.baseUrl);

  final ServerNode node;
  final Dio _dio;
  String? _token;
  bool _supportsActions = true;
  @override
  bool get supportsActions => _supportsActions;
  @override
  String get transport => 'REST';

  Options get _auth => Options(headers: {'Authorization': 'Bearer $_token'});

  @override
  Future<String> login(String password, {String? totp}) async {
    final response = await _dio.post<dynamic>('/api/auth/login', data: {
      'username': node.username,
      'password': password,
      if (totp != null && totp.isNotEmpty) 'token': totp,
    });
    if (response.statusCode == 404 ||
        _isHtml(response) ||
        ((response.statusCode ?? 500) < 300 && response.data is! Map)) {
      throw const RestUnavailable();
    }
    final data = jsonMap(response.data);
    if (data['tokenRequired'] != true && (response.statusCode ?? 500) >= 500) {
      _checked(response);
    }
    final token = readDockgeToken(data);
    _token = token;
    return token;
  }

  @override
  Future<({String token, String username})> lanLogin() async {
    final response = await _dio.post<dynamic>('/api/auth/lan-login',
        options: Options(
            followRedirects: false,
            validateStatus: (status) => status != null && status < 600));
    final status = response.statusCode ?? 0;
    if (status == 403 || status == 404 || _isHtml(response)) {
      throw LanLoginUnavailable(status: status == 403 ? 403 : 404);
    }
    final data = _checked(response);
    final username = jsonString(data['username']).trim();
    final token = jsonString(data['token']);
    if (data['authMode'] != 'lan' || username.isEmpty || token.isEmpty) {
      throw const NetworkException('Dockge 返回了无效的局域网登录会话。');
    }
    _token = token;
    return (token: token, username: username);
  }

  @override
  Future<void> resume(String token) async => _token = token;

  @override
  Future<List<BoundDockerApp>> sync() async {
    final response = await _dio.get<dynamic>('/api/stacks', options: _auth);
    if (response.statusCode == 404 ||
        _isHtml(response) ||
        ((response.statusCode ?? 500) < 300 && response.data is! Map)) {
      throw const RestUnavailable();
    }
    final data = _checked(response);
    _supportsActions = data['supportsActions'] != false;
    return jsonList(data['stacks'])
        .map(jsonMap)
        .where((stack) => jsonString(stack['name']).isNotEmpty)
        .map((stack) => decodeStack(node, stack))
        .toList();
  }

  @override
  Future<void> control(String name, StackAction action) async {
    final response = await _dio.post<dynamic>(
      '/api/stacks/${Uri.encodeComponent(name)}/${action.name}',
      options: _auth,
    );
    if ([404, 405, 501].contains(response.statusCode) ||
        response.data is! Map) {
      _supportsActions = false;
      throw const NetworkException('此节点未启用容器控制接口。');
    }
    _checked(response);
  }

  bool _isHtml(Response<dynamic> response) {
    final data = response.data;
    return data is String &&
        (data.trimLeft().startsWith('<') ||
            (response.headers
                    .value(Headers.contentTypeHeader)
                    ?.contains('text/html') ??
                false));
  }

  Json _checked(Response<dynamic> response) {
    final data = jsonMap(response.data);
    final status = response.statusCode ?? 0;
    if (status == 401 || status == 403) {
      throw NetworkException('节点登录已失效，请重新登录。', status: status);
    }
    if (status < 200 ||
        status >= 300 ||
        data['ok'] == false ||
        response.data is! Map) {
      throw NetworkException('Dockge 请求失败，请重试。', status: status);
    }
    return data;
  }

  @override
  void close() => _dio.close(force: true);
}
