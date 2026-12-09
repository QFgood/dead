import 'package:flutter/material.dart';

import '../../core/module/bound_docker_app.dart';
import '../../core/module/docker_app_module.dart';
import 'music_api.dart';
import 'music_scout_page.dart';

class MusicScoutModule extends DockerAppModule {
  const MusicScoutModule();

  @override
  String get id => 'music_scout';
  @override
  String get displayName => '巡音';
  @override
  String get description => '搜索、试听与夸克音乐库';
  @override
  IconData get icon => Icons.music_note_outlined;
  @override
  Color get brandColor => const Color(0xFF157C75);
  @override
  int get defaultHostPort => 3007;
  @override
  List<int> get preferredContainerPorts => const [8080, 3007];
  @override
  List<String> get preferredServices => const ['musicdl'];

  @override
  bool matches(BoundDockerApp app) =>
      RegExp(r'musicdl|soumuise|music[-_ ]?scout').hasMatch(
          [app.stackName, app.compose, ...app.urls].join(' ').toLowerCase());

  @override
  Future<bool> probe(BoundDockerApp app) async {
    final url = app.baseUrl;
    if (url == null) return false;
    final client = MusicApi(url);
    try {
      final data = await client
          .request('GET', '/api/health')
          .timeout(const Duration(seconds: 2));
      return data['status'] == 'ok' && data.containsKey('musicdl_version');
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  @override
  Widget buildEntryPage(BuildContext context, BoundDockerApp app) {
    final url = app.baseUrl;
    return url == null
        ? Scaffold(
            appBar: AppBar(title: const Text('巡音')),
            body: const Center(child: Text('请在全局设置中配置巡音服务端口。')))
        : MusicScoutPage(key: ValueKey(url), url: url);
  }
}
