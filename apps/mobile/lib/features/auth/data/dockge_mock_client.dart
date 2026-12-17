import '../../../core/module/bound_docker_app.dart';
import '../../../core/network/network_exceptions.dart';
import '../domain/server_node.dart';
import 'dockge_client.dart';

class DockgeMockClient implements DockgeClient {
  DockgeMockClient()
      : _apps = [
          for (final (name, port, count) in const [
            ('mediary-scout', 18080, 2),
            ('alist', 5244, 1),
            ('qbittorrent', 8080, 1),
            ('nginx-proxy', 81, 2),
            ('grafana', 3001, 0),
            ('homepage', 3002, 1),
          ])
            BoundDockerApp(
                stackName: name,
                displayName: name,
                host: ServerNode.demo.host,
                port: port,
                ports: [
                  DockerPortMapping(
                      service: 'web',
                      hostPort: port,
                      containerPort: name == 'mediary-scout' ? 3000 : port),
                ],
                urls: ['http://${ServerNode.demo.host}:$port'],
                status: count > 0
                    ? DockerStackStatus.running
                    : DockerStackStatus.exited,
                runningContainers: count),
        ];

  final List<BoundDockerApp> _apps;
  @override
  bool get supportsActions => true;
  @override
  String get transport => 'Mock';
  @override
  Future<String> login(String password, {String? totp}) async {
    if (password == '2fa' && totp == null) throw const TwoFactorRequired();
    if (password == '2fa' && totp != '123456') {
      throw const NetworkException('演示验证码为 123456。');
    }
    return 'mock-session';
  }

  @override
  Future<void> resume(String token) async {}

  @override
  Future<List<BoundDockerApp>> sync() async => List.unmodifiable(_apps);

  @override
  Future<void> control(String name, StackAction action) async {
    final index = _apps.indexWhere((app) => app.stackName == name);
    if (index < 0) throw const NetworkException('找不到该 Stack。');
    final running = action != StackAction.stop;
    final app = _apps[index];
    _apps[index] = app.copyWith(
      status: running ? DockerStackStatus.running : DockerStackStatus.exited,
      runningContainers:
          running ? (app.runningContainers > 0 ? app.runningContainers : 1) : 0,
    );
  }

  @override
  void close() {}
}
