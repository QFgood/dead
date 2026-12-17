import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter/foundation.dart';

abstract final class DioFactory {
  static Dio create(String baseUrl, {CookieJar? cookies}) {
    final dio = Dio(BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 15),
      validateStatus: (status) => status != null && status < 600,
      followRedirects: false,
    ));
    if (cookies != null && !kIsWeb) {
      dio.interceptors.add(CookieManager(cookies));
    }
    if (kDebugMode && !const bool.fromEnvironment('FLUTTER_TEST')) {
      dio.interceptors.add(InterceptorsWrapper(onResponse: (response, handler) {
        debugPrint(
            'HTTP ${response.requestOptions.method} → ${response.statusCode}');
        handler.next(response);
      }));
    }
    return dio;
  }
}
