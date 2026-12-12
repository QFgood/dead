import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/module/bound_docker_app.dart';
import '../../core/module/docker_app_module.dart';
import '../../core/network/dio_factory.dart';
import '../../core/network/network_exceptions.dart';
import 'presentation/scout_shell_page.dart';
import 'presentation/scout_providers.dart';

class MediaryScoutModule extends DockerAppModule {
  const MediaryScoutModule();

  @override
  String get id => 'mediary_scout';
  @override
  String get displayName => '巡影 Scout';
  @override
  String get description => '影视与动漫媒体库';
  @override
  IconData get icon => Icons.movie_outlined;
  @override
  Color get brandColor => const Color(0xFF7357DE);

  @override
  List<int> get preferredContainerPorts => const [3000];
  @override
  List<String> get preferredServices => const ['web'];

  @override
  bool matches(BoundDockerApp app) {
    final signature =
        [app.stackName, app.compose, ...app.urls].join(' ').toLowerCase();
    return const ['mediary', 'scout', 'mediatrack'].any(signature.contains);
  }

  @override
  Future<bool> probe(BoundDockerApp app) async {
    final url = app.baseUrl;
    if (url == null) return false;
    final dio = DioFactory.create(url);
    const deadline = Duration(seconds: 2);
    try {
      final health = await dio.get<dynamic>('/api/health').timeout(deadline);
      if (health.statusCode != 200 || jsonMap(health.data)['status'] != 'ok') {
        return false;
      }
      final bootstrap =
          await dio.get<dynamic>('/api/auth/bootstrap').timeout(deadline);
      return bootstrap.statusCode == 200 &&
          jsonMap(bootstrap.data)['singleUser'] is bool;
    } catch (_) {
      return false;
    } finally {
      dio.close(force: true);
    }
  }

  @override
  Future<List<ModuleNotice>> loadNotifications(
      Ref ref, BoundDockerApp app) async {
    final url = app.baseUrl;
    if (url == null) return const [];
    final instance = (url: url, stack: app.stackName);
    final events = ref.watch(scoutNotificationsProvider(instance).future);
    final readTime = ref.watch(scoutReadProvider(instance).future);
    final notes = await events;
    final read = await readTime;
    return [
      for (final note in notes)
        if (note.createdAt case final date?)
          (
            id: note.id,
            title: note.title,
            summary: note.body,
            createdAt: date,
            read: read != null && !date.isAfter(read)
          ),
    ];
  }

  @override
  Widget buildEntryPage(BuildContext context, BoundDockerApp app) =>
      ScoutShellPage(key: ValueKey(app.stackName), app: app);
}
