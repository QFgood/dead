import 'package:flutter/foundation.dart';

import '../network/network_exceptions.dart';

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

@immutable
class DockerPortMapping {
  const DockerPortMapping({
    required this.service,
    required this.hostPort,
    required this.containerPort,
    this.protocol = 'tcp',
    this.url,
  });

  final String service, protocol;
  final int hostPort;
  final int? containerPort;
  final String? url;

  static DockerPortMapping? parse(Object? raw) {
    final json = jsonMap(raw);
    // Old saved records stored only the numeric host port.
    final port = jsonInt(json['hostPort'] ?? raw);
    if (port == null || port < 1 || port > 65535) return null;
    return DockerPortMapping(
      service: jsonString(json['service']),
      hostPort: port,
      containerPort: jsonInt(json['containerPort']),
      protocol: jsonString(json['protocol'], 'tcp').toLowerCase(),
      url: json['url'] is String ? json['url'] as String : null,
    );
  }

  Json toJson() => {
        'service': service,
        'hostPort': hostPort,
        'containerPort': containerPort,
        'protocol': protocol,
        'url': url,
      };
}

const _unchanged = Object();
const _localHosts = {'localhost', '127.0.0.1', '0.0.0.0', '::1', '::'};

@immutable
class BoundDockerApp {
  BoundDockerApp({
    required this.stackName,
    required this.displayName,
    required this.host,
    this.port,
    this.scheme = 'http',
    this.customUrl,
    this.hasManualEndpoint = false,
    this.status = DockerStackStatus.unknown,
    this.runningContainers = 0,
    Iterable<String> urls = const [],
    Iterable<DockerPortMapping> ports = const [],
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
  final List<DockerPortMapping> ports;
  final bool hasManualEndpoint;

  String? get baseUrl {
    final url = webUri(customUrl ?? '');
    if (url != null) {
      final hostname = url.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
      final reachable =
          _localHosts.contains(hostname) ? url.replace(host: host) : url;
      final path = reachable.path.replaceFirst(RegExp(r'/+$'), '');
      return reachable.replace(path: path).toString();
    }
    if (port == null || host.isEmpty) return null;
    return Uri(scheme: scheme, host: host, port: port).toString();
  }

  String get endpointSource => hasManualEndpoint ? '手动覆盖' : 'Dockge 自动同步';

  BoundDockerApp resolveEndpoint({
    List<int> preferredContainerPorts = const [],
    List<String> preferredServices = const [],
    int? defaultHostPort,
    int? manualPort,
    Uri? manualUrl,
  }) {
    final mapped = ports.where((port) => port.protocol == 'tcp');
    final preferred = mapped
            .where(
                (port) => preferredContainerPorts.contains(port.containerPort))
            .firstOrNull ??
        mapped
            .where((port) =>
                preferredServices.contains(port.service.toLowerCase()))
            .firstOrNull ??
        mapped.firstOrNull;
    final mappingUrl = webUri(preferred?.url ?? '');
    final fallback = preferred == null
        ? urls.map(webUri).whereType<Uri>().firstOrNull
        : null;
    final automaticUrl =
        mappingUrl?.replace(port: preferred?.hostPort) ?? fallback;
    final override = manualUrl != null || manualPort != null;
    final url = manualUrl ?? (override ? null : automaticUrl);
    return copyWith(
      port: manualUrl?.port ??
          manualPort ??
          preferred?.hostPort ??
          fallback?.port ??
          defaultHostPort,
      scheme: manualUrl?.scheme ?? automaticUrl?.scheme ?? scheme,
      customUrl: url?.toString(),
      hasManualEndpoint: override,
    );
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
        hasManualEndpoint: json['hasManualEndpoint'] == true,
        status: DockerStackStatus.parse(json['status']),
        runningContainers: int.tryParse('${json['runningContainers']}') ?? 0,
        urls: (json['urls'] is List ? json['urls'] as List : const [])
            .whereType<String>(),
        ports: (json['ports'] is List ? json['ports'] as List : const [])
            .map(DockerPortMapping.parse)
            .whereType<DockerPortMapping>(),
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
        'ports': ports.map((port) => port.toJson()).toList(),
        'hasManualEndpoint': hasManualEndpoint,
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
    Iterable<DockerPortMapping>? ports,
    bool? hasManualEndpoint,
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
        hasManualEndpoint: hasManualEndpoint ?? this.hasManualEndpoint,
        matchedModuleId: identical(matchedModuleId, _unchanged)
            ? this.matchedModuleId
            : matchedModuleId as String?,
      );
}
