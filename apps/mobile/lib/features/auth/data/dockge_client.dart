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

abstract interface class LanDockgeClient {
  Future<({String token, String username})> lanLogin();
}

class LanLoginUnavailable extends NetworkException {
  const LanLoginUnavailable({required int status})
      : super('此节点无法使用局域网免密登录，请输入账号和密码。', status: status);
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
  final urls = {
    for (final raw in jsonList(stack['urls']))
      if (webUri(jsonString(raw)) case final uri?) uri.toString(),
    for (final link in jsonList(details['links']))
      if (webUri(jsonString(jsonMap(link)['url'])) case final uri?)
        uri.toString(),
  };
  final status = DockerStackStatus.parse(stack['status']);
  return BoundDockerApp(
    stackName: name,
    displayName: name,
    host: node.host,
    status: status,
    urls: urls,
    ports: jsonList(stack['ports'])
        .map(DockerPortMapping.parse)
        .whereType<DockerPortMapping>(),
    runningContainers: jsonInt(details['runningContainers']) ??
        jsonInt(stack['runningContainers']) ??
        0,
    compose: jsonString(stack['composeYAML'], jsonString(stack['compose'])),
  ).resolveEndpoint();
}
