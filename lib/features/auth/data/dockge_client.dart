import '../../../core/module/bound_docker_app.dart';
import '../../../core/network/network_exceptions.dart';
import '../domain/server_node.dart';

enum StackAction {
  start('启动'),
  stop('停止'),
  restart('重启');

  const StackAction(this.label);
  final String label;
}

class TwoFactorRequired implements Exception {
  const TwoFactorRequired();
}

class RestUnavailable implements Exception {
  const RestUnavailable();
}

abstract class DockgeClient {
  bool get supportsActions;
  String get transport;

  Future<String> login(String password, {String? totp});
  Future<void> resume(String token);
  Future<List<BoundDockerApp>> sync();
  Future<void> control(String name, StackAction action);
  void close();
}

String readDockgeToken(Json json) {
  if (json['tokenRequired'] == true) throw const TwoFactorRequired();
  final token = jsonString(json['token']);
  if (json['ok'] != true || token.isEmpty) {
    throw const NetworkException('登录失败，请检查账号、密码或验证码。', status: 401);
  }
  return token;
}

BoundDockerApp decodeStack(ServerNode node, Json stack,
    {Json details = const {}}) {
  final name = jsonString(stack['name']);
  final ports = <int>{};
  final urls = <String>{};
  void addUrl(Object? raw, {bool configured = true}) {
    final url = webUri(jsonString(raw));
    if (url == null) return;
    if (configured) urls.add(url.toString());
    if (url.hasPort) ports.add(url.port);
  }

  for (final url in jsonList(stack['urls'])) {
    addUrl(url);
  }
  for (final link in jsonList(details['links'])) {
    addUrl(jsonMap(link)['url']);
  }
  final customUrl = urls.firstOrNull;
  for (final raw in jsonList(stack['ports'])) {
    final mapping = jsonMap(raw);
    if (mapping['protocol'] == 'udp') continue;
    final port = jsonInt(mapping['hostPort']);
    if (port != null && port > 0 && port <= 65535) ports.add(port);
    addUrl(mapping['url']);
  }
  final status = DockerStackStatus.parse(stack['status']);
  return BoundDockerApp(
    stackName: name,
    displayName: name,
    host: node.host,
    port: ports.firstOrNull,
    scheme: node.scheme,
    status: status,
    customUrl: customUrl,
    urls: urls,
    ports: ports,
    runningContainers: jsonInt(details['runningContainers']) ??
        jsonInt(stack['runningContainers']) ??
        0,
    compose: jsonString(stack['composeYAML'], jsonString(stack['compose'])),
  );
}
