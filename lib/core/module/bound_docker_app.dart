import 'package:flutter/foundation.dart';

enum DockerStackStatus {
  unknown('未知'),
  draft('草稿'),
  created('已创建'),
  running('运行中'),
  exited('已停止');

  const DockerStackStatus(this.label);
  final String label;

  static DockerStackStatus parse(Object? raw) {
    final index = int.tryParse('$raw');
    if (index != null && index >= 0 && index < values.length) {
      return values[index];
    }
    return values.firstWhere(
      (status) => status.name == raw,
      orElse: () => unknown,
    );
  }
}

const _unchanged = Object();

@immutable
class BoundDockerApp {
  BoundDockerApp({
    required this.stackName,
    required this.displayName,
    required this.host,
    this.port,
    this.scheme = 'http',
    this.customUrl,
    this.status = DockerStackStatus.unknown,
    this.runningContainers = 0,
    Iterable<String> urls = const [],
    Iterable<int> ports = const [],
    this.matchedModuleId,
    this.compose = '',
  })  : urls = List.unmodifiable(urls),
        ports = List.unmodifiable(ports);

  final String stackName, displayName, host, scheme, compose;
  final int? port;
  final String? customUrl, matchedModuleId;
  final DockerStackStatus status;
  final int runningContainers;
  final List<String> urls;
  final List<int> ports;

  String get baseUrl {
    final url = customUrl;
    if (url != null && url.isNotEmpty) {
      return url.replaceFirst(RegExp(r'/+$'), '');
    }
    return Uri(scheme: scheme, host: host, port: port).toString();
  }

  factory BoundDockerApp.fromJson(Map<String, dynamic> json) => BoundDockerApp(
        stackName: json['stackName']?.toString() ?? '',
        displayName: json['displayName']?.toString() ??
            json['stackName']?.toString() ??
            '',
        host: json['host']?.toString() ?? '',
        port: int.tryParse('${json['port']}'),
        scheme: json['scheme']?.toString() ?? 'http',
        customUrl: json['customUrl'] is String ? json['customUrl'] : null,
        status: DockerStackStatus.parse(json['status']),
        runningContainers: int.tryParse('${json['runningContainers']}') ?? 0,
        urls: (json['urls'] is List ? json['urls'] as List : const [])
            .whereType<String>(),
        ports: (json['ports'] is List ? json['ports'] as List : const [])
            .whereType<int>(),
        matchedModuleId:
            json['matchedModuleId'] is String ? json['matchedModuleId'] : null,
        compose: json['compose']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
        'stackName': stackName,
        'displayName': displayName,
        'host': host,
        'port': port,
        'scheme': scheme,
        'customUrl': customUrl,
        'status': status.name,
        'runningContainers': runningContainers,
        'urls': urls,
        'ports': ports,
        'matchedModuleId': matchedModuleId,
        'compose': compose,
      };

  BoundDockerApp copyWith({
    String? stackName,
    String? displayName,
    String? host,
    String? scheme,
    String? compose,
    Object? port = _unchanged,
    Object? customUrl = _unchanged,
    DockerStackStatus? status,
    int? runningContainers,
    Iterable<String>? urls,
    Iterable<int>? ports,
    Object? matchedModuleId = _unchanged,
  }) =>
      BoundDockerApp(
        stackName: stackName ?? this.stackName,
        displayName: displayName ?? this.displayName,
        host: host ?? this.host,
        scheme: scheme ?? this.scheme,
        compose: compose ?? this.compose,
        port: identical(port, _unchanged) ? this.port : port as int?,
        customUrl: identical(customUrl, _unchanged)
            ? this.customUrl
            : customUrl as String?,
        status: status ?? this.status,
        runningContainers: runningContainers ?? this.runningContainers,
        urls: urls ?? this.urls,
        ports: ports ?? this.ports,
        matchedModuleId: identical(matchedModuleId, _unchanged)
            ? this.matchedModuleId
            : matchedModuleId as String?,
      );
}
