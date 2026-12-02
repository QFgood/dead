import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';

@immutable
class ServerNode {
  const ServerNode(
      {required this.host,
      this.port = 5001,
      this.scheme = 'http',
      this.username = '',
      this.name = '',
      this.isMock = false});

  static const demo =
      ServerNode(host: '192.168.1.10', name: 'HomeLab-NAS', isMock: true);

  final String host, scheme, username, name;
  final int port;
  final bool isMock;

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
      );

  Json toJson() => {
        'host': host,
        'port': port,
        'scheme': scheme,
        'username': username,
        'name': name,
        'isMock': isMock
      };

  ServerNode copyWith(
          {String? host,
          int? port,
          String? scheme,
          String? username,
          String? name,
          bool? isMock}) =>
      ServerNode(
          host: host ?? this.host,
          port: port ?? this.port,
          scheme: scheme ?? this.scheme,
          username: username ?? this.username,
          name: name ?? this.name,
          isMock: isMock ?? this.isMock);
}
