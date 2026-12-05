import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/module/bound_docker_app.dart';
import '../domain/server_node.dart';
import 'dockge_client.dart';
import 'dockge_mock_client.dart';
import 'dockge_rest_client.dart';
import 'dockge_socket_client.dart';

final dockgeRepositoryProvider = Provider((ref) => DockgeRepository());

class DockgeRepository {
  DockgeRepository(
      {this.rest = DockgeRestClient.new, this.socket = DockgeSocketClient.new});

  final DockgeClient Function(ServerNode node) rest, socket;
  final _mock = DockgeMockClient();

  Future<(ServerNode, DockgeClient, String, List<BoundDockerApp>)> connectLan(
      ServerNode node) async {
    final client = rest(node);
    try {
      if (client is! LanDockgeClient) {
        throw const LanLoginUnavailable(status: 404);
      }
      final session = await (client as LanDockgeClient).lanLogin();
      final signedIn =
          node.copyWith(username: session.username, authMode: NodeAuthMode.lan);
      return (signedIn, client, session.token, await client.sync());
    } catch (_) {
      client.close();
      rethrow;
    }
  }

  Future<(DockgeClient, String, List<BoundDockerApp>)> connect(ServerNode node,
      {String? password, String? totp, String? token}) async {
    Future<(DockgeClient, String, List<BoundDockerApp>)> run(
        DockgeClient client) async {
      try {
        var jwt = token;
        if (jwt == null) {
          jwt = await client.login(password ?? '', totp: totp);
        } else {
          await client.resume(jwt);
        }
        return (client, jwt, await client.sync());
      } catch (_) {
        client.close();
        rethrow;
      }
    }

    if (node.isMock) return run(_mock);
    try {
      return await run(rest(node));
    } on RestUnavailable {
      return run(socket(node));
    }
  }
}
