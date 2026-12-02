import 'package:flutter/material.dart';

import 'bound_docker_app.dart';

abstract class DockerAppModule {
  const DockerAppModule();

  String get id;
  String get displayName;
  String get description;
  IconData get icon;
  Color get brandColor;

  bool matches(BoundDockerApp app);
  Future<bool> probe(BoundDockerApp app) async => false;
  Widget buildEntryPage(BuildContext context, BoundDockerApp app);
}
