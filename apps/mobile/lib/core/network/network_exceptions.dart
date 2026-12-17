import 'dart:async';
import 'dart:convert';
import 'dart:io' show HandshakeException, SocketException;

import 'package:dio/dio.dart';

class NetworkException implements Exception {
  const NetworkException(this.message, {this.status});
  final String message;
  final int? status;

  static String describeRequest(Object error) {
    final status = switch (error) {
      NetworkException(:final status) => status,
      DioException(:final response) => response?.statusCode,
      _ => null,
    };
    final message = describe(error);
    return status != null && status >= 400
        ? 'HTTP $status · $message'
        : message;
  }

  static String? serverErrorSummary(Object? body) {
    if (body is String && body.trimLeft().startsWith('{')) {
      try {
        body = jsonDecode(body);
      } on FormatException {
        return null;
      }
    }
    final details = jsonMap(body);
    for (final value in [details['error'], details['message']]) {
      if (value is! String || value.trim().isEmpty) continue;
      final summary = value.trim().split(RegExp(r'[\r\n]')).first;
      return String.fromCharCodes(summary.runes.take(240));
    }
    return null;
  }

  static String describe(Object error) {
    if (error is NetworkException) return error.message;
    if (error is TimeoutException) return '连接超时，请检查地址和网络后重试。';
    if (error is HandshakeException) {
      return 'HTTPS 握手失败。自签名证书需由设备信任，请检查证书和域名。';
    }
    if (error is SocketException) {
      if (error.message.toLowerCase().contains('connection refused') ||
          [61, 111, 10061].contains(error.osError?.errorCode)) {
        return '连接被拒绝，请检查端口和容器状态。';
      }
      return '无法连接服务器，请检查地址、端口和局域网连接。';
    }
    if (error is DioException) {
      if (error.error is NetworkException) return describe(error.error!);
      if (error.error is HandshakeException || error.error is SocketException) {
        return describe(error.error!);
      }
      if (error.response?.statusCode == 401) return '登录凭据已失效，请重新登录。';
      if (error.response?.statusCode == 403) return '当前账号没有此操作的权限。';
      if ((error.response?.statusCode ?? 0) >= 500) {
        final summary = serverErrorSummary(error.response?.data);
        if (summary != null) return summary;
      }
      return switch (error.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.sendTimeout ||
        DioExceptionType.receiveTimeout =>
          '连接超时，请检查地址和网络后重试。',
        DioExceptionType.badCertificate => '无法验证服务器证书。自签名证书需由设备信任，请检查证书和域名。',
        DioExceptionType.connectionError => '无法连接服务器，请检查地址、端口和局域网连接。',
        _ => '请求失败，请稍后重试。',
      };
    }
    return '操作失败，请稍后重试。';
  }
}

typedef Json = Map<String, dynamic>;

Json jsonMap(Object? value) => value is Map
    ? value.map((key, item) => MapEntry(key.toString(), item))
    : {};

List<dynamic> jsonList(Object? value) => value is List ? value : const [];
String jsonString(Object? value, [String fallback = '']) =>
    value is String ? value : fallback;
int? jsonInt(Object? value) => int.tryParse('$value');

Uri? webUri(String value) {
  final uri = Uri.tryParse(value.trim());
  return uri != null &&
          const ['http', 'https'].contains(uri.scheme) &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty
      ? uri
      : null;
}
