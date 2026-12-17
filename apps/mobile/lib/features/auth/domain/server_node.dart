import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';

enum NodeAuthMode { password, lan }

@immutable
class ServerNode {
  const ServerNode(
      {required this.host,
      this.port = 5001,
      this.scheme = 'http',
      this.username = '',
      this.name = '',
      this.isMock = false,
      this.authMode = NodeAuthMode.password});

  static const demo =
      ServerNode(host: '192.168.1.10', name: 'HomeLab-NAS', isMock: true);

  final String host, scheme, username, name;
  final int port;
  final bool isMock;
  final NodeAuthMode authMode;

  String get baseUrl => Uri(scheme: scheme, host: host, port: port).toString();
  String get id => isMock ? 'mock' : '$baseUrl|$username';
  String get address => Uri(host: host, port: port).authority;
  String get label => name.isEmpty ? address : name;

  factory ServerNode.fromJson(Json json) => ServerNode(
        host: jsonString(json['host']),
        port: jsonInt(json['port']) ?? 5001,
        scheme: jsonString(json['scheme'], 'http'),
        username: jsonString(json['username']),
        name: jsonString(json['name']),
        isMock: json['isMock'] == true,
        authMode: json['authMode'] == 'lan'
            ? NodeAuthMode.lan
            : NodeAuthMode.password,
      );

  Json toJson() => {
        'host': host,
        'port': port,
        'scheme': scheme,
        'username': username,
        'name': name,
        'isMock': isMock,
        if (authMode == NodeAuthMode.lan) 'authMode': authMode.name,
      };

  ServerNode copyWith(
          {String? host,
          int? port,
          String? scheme,
          String? username,
          String? name,
          bool? isMock,
          NodeAuthMode? authMode}) =>
      ServerNode(
          host: host ?? this.host,
          port: port ?? this.port,
          scheme: scheme ?? this.scheme,
          username: username ?? this.username,
          name: name ?? this.name,
          isMock: isMock ?? this.isMock,
          authMode: authMode ?? this.authMode);
}
