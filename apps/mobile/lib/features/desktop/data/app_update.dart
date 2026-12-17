import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pub_semver/pub_semver.dart';

import '../../../core/network/network_exceptions.dart';

const dockDeskReleaseRepository = 'QFgood/dead';

typedef AppUpdateRelay = ({Uri base, String token});

String appUpdateErrorDetails(Object error) {
  if (error is DioException) {
    final response = error.response;
    final reason = jsonString(jsonMap(response?.data)['msg']);
    if (response?.statusCode case final status?) {
      return 'HTTP $status${reason.isEmpty ? '' : ' · $reason'}';
    }
    return error.message ?? error.error?.toString() ?? error.type.name;
  }
  if (error is TimeoutException) return error.message ?? '连接超时';
  if (error is NetworkException) return NetworkException.describeRequest(error);
  return error.toString();
}

Uri _dockgeUpdateEndpoint(Uri base, Uri endpoint) {
  final directory =
      base.replace(path: '${base.path.replaceFirst(RegExp(r'/+$'), '')}/');
  return directory.resolveUri(Uri(
      path: endpoint.path.substring(1),
      query: endpoint.hasQuery ? endpoint.query : null));
}

String _relayFallbackReason(Object error) {
  if (error is TimeoutException ||
      error is DioException &&
          const {
            DioExceptionType.connectionTimeout,
            DioExceptionType.sendTimeout,
            DioExceptionType.receiveTimeout
          }.contains(error.type)) {
    return '请求超时';
  }
  if (error is DioException && error.response?.statusCode == 404) {
    return 'HTTP 404，请更新 Dockge';
  }
  return appUpdateErrorDetails(error);
}

Version? releaseVersion(String value) {
  final normalized = value.trim().replaceFirst(RegExp(r'^[vV]'), '');
  try {
    return Version.parse(normalized.split('+').first);
  } on FormatException {
    return null;
  }
}

class AppRelease {
  const AppRelease({
    required this.version,
    required this.notes,
    this.arm64,
    this.universal,
    this.relayPaths = const {},
    this.relayFallbackReason,
  });

  final Version version;
  final String notes;
  final Uri? arm64, universal;
  final Map<Uri, Uri> relayPaths;
  final String? relayFallbackReason;

  Uri? apk({required bool supportsArm64}) =>
      supportsArm64 ? arm64 ?? universal : universal;

  bool isNewerThan(Version installed) => version > installed;

  factory AppRelease.fromJson(Json json) {
    final tag = jsonString(json['tag_name']);
    final version = releaseVersion(tag);
    if (version == null) throw const FormatException('Invalid release version');
    Uri? arm64;
    Uri? universal;
    for (final raw in jsonList(json['assets'])) {
      final asset = jsonMap(raw);
      final name = jsonString(asset['name']);
      final url = webUri(jsonString(asset['browser_download_url']));
      if (url == null ||
          url.scheme != 'https' ||
          url.host != 'github.com' ||
          url.port != 443 ||
          url.path !=
              '/$dockDeskReleaseRepository/releases/download/$tag/$name') {
        continue;
      }
      if (name.endsWith('-arm64-v8a.apk')) arm64 ??= url;
      if (name.endsWith('-universal.apk') || name == 'DockDesk-$tag.apk') {
        universal ??= url;
      }
    }
    return AppRelease(
      version: version,
      notes: jsonString(json['body']).trim(),
      arm64: arm64,
      universal: universal,
    );
  }

  factory AppRelease.fromDockge(Json json, Uri base) {
    final tag = jsonString(json['tagName']);
    final version = releaseVersion(tag);
    if (json['ok'] != true ||
        version == null ||
        releaseVersion(jsonString(json['version'])) != version) {
      throw const FormatException('Dockge 返回了无效的版本信息');
    }
    final paths = <Uri, Uri>{};
    Uri? arm64;
    Uri? universal;
    final assets = jsonList(json['assets']);
    for (final raw in assets.isEmpty ? [json] : assets) {
      final asset = jsonMap(raw);
      final path = Uri.tryParse(jsonString(asset['downloadPath']));
      final direct = webUri(jsonString(asset['directDownloadUrl']));
      final name = jsonString(asset['assetName']);
      if (!RegExp(r'^[\w.-]{1,180}\.apk$', caseSensitive: false)
              .hasMatch(name) ||
          path == null ||
          path.hasAuthority ||
          path.hasScheme ||
          path.hasFragment ||
          path.path != '/api/app-update/download' ||
          path.queryParameters['tag'] != tag ||
          path.queryParametersAll.values.any((values) => values.length != 1) ||
          path.queryParameters.keys
              .any((key) => key != 'tag' && key != 'asset') ||
          (path.queryParameters['asset'] != null &&
              path.queryParameters['asset'] != name) ||
          direct == null ||
          direct.scheme != 'https' ||
          direct.host != 'github.com' ||
          direct.port != 443 ||
          direct.hasQuery ||
          direct.hasFragment) {
        continue;
      }
      final segments = direct.pathSegments;
      if (segments.length != 6 ||
          segments[2] != 'releases' ||
          segments[3] != 'download' ||
          segments[4] != tag ||
          segments[5] != name) {
        continue;
      }
      if (name.endsWith('-arm64-v8a.apk')) {
        arm64 ??= direct;
      } else if (name.endsWith('-universal.apk') ||
          !name.contains(RegExp(r'-(armeabi-v7a|x86_64|x86)\.apk$',
              caseSensitive: false))) {
        universal ??= direct;
      }
      paths[direct] = _dockgeUpdateEndpoint(base, path);
    }
    if (arm64 == null && universal == null) {
      throw const FormatException('Dockge 未返回可使用的 APK 地址');
    }
    return AppRelease(
      version: version,
      notes: jsonString(json['releaseNotes']).trim(),
      arm64: arm64,
      universal: universal,
      relayPaths: Map.unmodifiable(paths),
    );
  }
}

class AppUpdateClient {
  AppUpdateClient({Dio? dio, Future<Directory> Function()? temporaryDirectory})
      : _temporaryDirectory = temporaryDirectory ?? getTemporaryDirectory,
        _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 30),
            ));

  static const _installer = MethodChannel('dockdesk/app_update');
  final Dio _dio;
  final Future<Directory> Function() _temporaryDirectory;

  Future<AppRelease> latest() async {
    final response = await _dio.get<dynamic>(
        'https://api.github.com/repos/$dockDeskReleaseRepository/releases/latest',
        options: Options(headers: {'Accept': 'application/vnd.github+json'}));
    return AppRelease.fromJson(jsonMap(response.data));
  }

  Future<AppRelease> latestWithRelay(AppUpdateRelay? relay) async {
    if (relay == null) return latest();
    final cancel = CancelToken();
    try {
      final response = await _dio
          .get<dynamic>(
        _dockgeUpdateEndpoint(relay.base, Uri(path: '/api/app-update/latest'))
            .toString(),
        options: _relayOptions(relay.token)
            .copyWith(receiveTimeout: const Duration(seconds: 15)),
        cancelToken: cancel,
      )
          .timeout(const Duration(seconds: 15), onTimeout: () {
        cancel.cancel();
        throw TimeoutException('Dockge 中转检查超时');
      });
      return AppRelease.fromDockge(jsonMap(response.data), relay.base);
    } catch (relayError) {
      try {
        final release = await latest();
        return AppRelease(
          version: release.version,
          notes: release.notes,
          arm64: release.arm64,
          universal: release.universal,
          relayFallbackReason: _relayFallbackReason(relayError),
        );
      } catch (directError) {
        throw NetworkException('Dockge 中转：${appUpdateErrorDetails(relayError)}'
            '\nGitHub 直连：${appUpdateErrorDetails(directError)}');
      }
    }
  }

  Options _relayOptions(String token) => Options(
      headers: {'Authorization': 'Bearer $token'}, followRedirects: false);

  Future<File> downloadWithRelay(Uri direct,
      {required Uri? relayUrl,
      required AppUpdateRelay? relay,
      required ValueChanged<bool> onSourceChanged,
      ValueChanged<String>? onRelayFallback,
      required ProgressCallback onProgress,
      required CancelToken cancel}) async {
    if (relayUrl != null &&
        relay != null &&
        relayUrl.origin == relay.base.origin &&
        relayUrl.path ==
            _dockgeUpdateEndpoint(
                    relay.base, Uri(path: '/api/app-update/download'))
                .path) {
      onSourceChanged(true);
      try {
        return await _download(relayUrl,
            cancel: cancel,
            onProgress: onProgress,
            options: _relayOptions(relay.token)
                .copyWith(receiveTimeout: const Duration(seconds: 25)));
      } catch (relayError) {
        if (cancel.isCancelled) rethrow;
        onRelayFallback?.call(_relayFallbackReason(relayError));
        onSourceChanged(false);
        try {
          return await download(direct, cancel: cancel, onProgress: onProgress);
        } catch (directError) {
          if (cancel.isCancelled) rethrow;
          throw NetworkException(
              'Dockge 中转：${appUpdateErrorDetails(relayError)}'
              '\nGitHub 直连：${appUpdateErrorDetails(directError)}');
        }
      }
    }
    onSourceChanged(false);
    return download(direct, cancel: cancel, onProgress: onProgress);
  }

  Future<bool> supportsArm64() async =>
      await _installer.invokeMethod<bool>('supportsArm64') ?? false;

  Future<File> download(Uri url,
          {required ProgressCallback onProgress,
          required CancelToken cancel}) =>
      _download(url, cancel: cancel, onProgress: onProgress);

  Future<File> _download(Uri url,
      {required ProgressCallback onProgress,
      required CancelToken cancel,
      Options? options}) async {
    final cache = await _temporaryDirectory();
    final updates = Directory('${cache.path}/dockdesk-updates');
    await updates.create(recursive: true);
    final folder = await updates.createTemp('apk-');
    final file = File('${folder.path}/update.apk');
    try {
      final response = await _dio.download(url.toString(), file.path,
          onReceiveProgress: onProgress, cancelToken: cancel, options: options);
      if (options != null) {
        final contentType = response.headers.value(Headers.contentTypeHeader);
        final size = int.tryParse(
            response.headers.value(Headers.contentLengthHeader) ?? '');
        if (contentType?.split(';').first !=
                'application/vnd.android.package-archive' ||
            (size != null && size != await file.length())) {
          throw const NetworkException('Dockge 返回的 APK 类型或长度不正确。');
        }
      }
      return file;
    } catch (_) {
      await folder.delete(recursive: true);
      rethrow;
    }
  }

  Future<bool> install(File file) async =>
      await _installer.invokeMethod<bool>('installApk', file.path) ?? false;

  void close() => _dio.close(force: true);
}
