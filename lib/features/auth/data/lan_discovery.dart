import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/network_exceptions.dart';
import '../domain/server_node.dart';

final lanDiscoveryProvider = Provider((ref) => LanDiscovery());

bool isLanAddress(String host) {
  final address = InternetAddress.tryParse(host);
  if (address == null) return false;
  final bytes = address.rawAddress;
  if (bytes.length == 16) {
    if (bytes.take(10).every((byte) => byte == 0) &&
        bytes[10] == 255 &&
        bytes[11] == 255) {
      return _isLanIpv4(bytes[12], bytes[13]);
    }
    return address.isLoopback ||
        (bytes[0] & 0xfe) == 0xfc ||
        (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80);
  }
  return _isLanIpv4(bytes[0], bytes[1]);
}

bool _isLanIpv4(int a, int b) =>
    a == 127 ||
    a == 10 ||
    (a == 172 && b >= 16 && b <= 31) ||
    (a == 192 && b == 168);

String? privateSubnet24(String address) {
  final parts = address.split('.').map(int.tryParse).toList();
  if (parts.length != 4 ||
      parts.any((part) => part == null || part < 0 || part > 255)) {
    return null;
  }
  final [a, b, c, _] = parts;
  if (a != 10 &&
      !(a == 192 && b == 168) &&
      !(a == 172 && b! >= 16 && b <= 31) &&
      !(a == 169 && b == 254)) {
    return null;
  }
  return '$a.$b.$c';
}

ServerNode? parseDiscoveredDockge(String host, Object? data,
    {bool legacy = false}) {
  final json = jsonMap(data);
  final service = jsonString(json['service']).toLowerCase();
  if (service != 'dockge-o0521' && !(legacy && service == 'dockge')) {
    return null;
  }
  if (json['ok'] != true && !(legacy && json['status'] == 'ok')) return null;
  final port = jsonInt(json['port']) ?? 5001;
  if (port < 1 || port > 65535) return null;
  final name = jsonString(json['name'], jsonString(json['hostname'])).trim();
  return ServerNode(host: host, port: port, name: name);
}

class LanDiscovery {
  LanDiscovery({this.wifiAddress = _wifiAddress, this.probe = _probe});

  final Future<String?> Function() wifiAddress;
  final Future<ServerNode?> Function(String host, CancelToken token) probe;

  static Future<String?> _wifiAddress() async {
    if (kIsWeb) return null;
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        return await const MethodChannel('dockdesk/lan')
            .invokeMethod<String>('wifiIPv4');
      } on MissingPluginException {
        return null;
      }
    }
    if (defaultTargetPlatform != TargetPlatform.iOS) return null;
    final interfaces =
        await NetworkInterface.list(type: InternetAddressType.IPv4);
    return interfaces
        .where((net) => net.name == 'en0')
        .expand((net) => net.addresses)
        .firstOrNull
        ?.address;
  }

  Future<bool> scan(CancelToken cancel, ValueChanged<ServerNode> onNode) async {
    final prefix = privateSubnet24(await wifiAddress() ?? '');
    if (prefix == null) return false;
    for (var start = 1; start <= 254 && !cancel.isCancelled; start += 32) {
      await Future.wait([
        for (var end = start; end < start + 32 && end <= 254; end++)
          probe('$prefix.$end', cancel).then((node) {
            if (node != null && !cancel.isCancelled) onNode(node);
          }),
      ]);
    }
    return true;
  }

  static Future<ServerNode?> _probe(String host, CancelToken cancel) async {
    const timeout = Duration(milliseconds: 600);
    final dio = Dio(BaseOptions(
      baseUrl: 'http://$host:5001',
      connectTimeout: timeout,
      receiveTimeout: timeout,
      followRedirects: false,
      validateStatus: (_) => true,
    ));
    Future<ServerNode?> request() async {
      for (final path in ['/api/discover', '/api/health']) {
        final response = await dio.get<dynamic>(path, cancelToken: cancel);
        if (response.statusCode != 200) continue;
        final result = parseDiscoveredDockge(host, response.data,
            legacy: path == '/api/health');
        if (result != null) return result;
      }
      return null;
    }

    try {
      return await request().timeout(timeout);
    } on DioException {
      return null;
    } on TimeoutException {
      return null;
    } finally {
      dio.close(force: true);
    }
  }
}
