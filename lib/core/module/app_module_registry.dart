import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bound_docker_app.dart';
import 'docker_app_module.dart';
import '../../modules/mediary_scout/mediary_scout_module.dart';
import '../../modules/music_scout/music_scout_module.dart';

final appModuleRegistryProvider = Provider(
  (ref) => AppModuleRegistry(const [MusicScoutModule(), MediaryScoutModule()]),
);

class AppModuleRegistry {
  AppModuleRegistry(Iterable<DockerAppModule> modules)
      : modules = List.unmodifiable(modules);

  final List<DockerAppModule> modules;

  DockerAppModule? byId(String? id) {
    for (final module in modules) {
      if (module.id == id) return module;
    }
    return null;
  }

  DockerAppModule? match(BoundDockerApp app) {
    final assigned = byId(app.matchedModuleId);
    if (assigned != null) return assigned;
    for (final module in modules) {
      if (module.matches(app)) return module;
    }
    return null;
  }
}
