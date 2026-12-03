import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pub_semver/pub_semver.dart';

import '../../../core/network/network_exceptions.dart';

const dockDeskReleaseRepository = 'QFgood/dead';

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
  });

  final Version version;
  final String notes;
  final Uri? arm64, universal;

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
      if (name.endsWith('-universal.apk')) universal ??= url;
    }
    return AppRelease(
      version: version,
      notes: jsonString(json['body']).trim(),
      arm64: arm64,
      universal: universal,
    );
  }
}

class AppUpdateClient {
  AppUpdateClient({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 30),
            ));

  static const _installer = MethodChannel('dockdesk/app_update');
  final Dio _dio;

  Future<AppRelease> latest() async {
    final response = await _dio.get<dynamic>(
        'https://api.github.com/repos/$dockDeskReleaseRepository/releases/latest',
        options: Options(headers: {'Accept': 'application/vnd.github+json'}));
    return AppRelease.fromJson(jsonMap(response.data));
  }

  Future<bool> supportsArm64() async =>
      await _installer.invokeMethod<bool>('supportsArm64') ?? false;

  Future<File> download(Uri url,
      {required ProgressCallback onProgress,
      required CancelToken cancel}) async {
    final cache = await getTemporaryDirectory();
    final updates = Directory('${cache.path}/dockdesk-updates');
    await updates.create(recursive: true);
    final folder = await updates.createTemp('apk-');
    final file = File('${folder.path}/update.apk');
    try {
      await _dio.download(url.toString(), file.path,
          onReceiveProgress: onProgress, cancelToken: cancel);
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
