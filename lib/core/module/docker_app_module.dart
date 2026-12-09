import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bound_docker_app.dart';

typedef ModuleNotice = ({
  String id,
  String title,
  String summary,
  DateTime createdAt,
  bool read,
});

abstract class DockerAppModule {
  const DockerAppModule();

  String get id;
  String get displayName;
  String get description;
  IconData get icon;
  Color get brandColor;

  List<int> get preferredContainerPorts => const [];
  List<String> get preferredServices => const [];
  int? get defaultHostPort => null;

  bool matches(BoundDockerApp app);
  Future<bool> probe(BoundDockerApp app) async => false;
  Future<List<ModuleNotice>> loadNotifications(
          Ref ref, BoundDockerApp app) async =>
      const [];
  Widget buildEntryPage(BuildContext context, BoundDockerApp app);
}
