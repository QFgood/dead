import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dockdesk/features/desktop/data/app_update.dart';
import 'package:flutter_test/flutter_test.dart';

const _tag = 'v0.1.12';
const _name = 'DockDesk-$_tag-universal.apk';
const _direct = 'https://github.com/QFgood/dead/releases/download/$_tag/$_name';
const _downloadPath = '/api/app-update/download?tag=$_tag&asset=$_name';
const _apk = [0x50, 0x4b, 3, 4, 53, 10];
final _relay = (base: Uri.parse('http://nas.local:5001'), token: 'fixture-jwt');

void main() {
  test('Dockge metadata uses the authenticated relay and selects APK variants',
      () async {
    final calls = <RequestOptions>[];
    final client = _client(calls, (_) => _json(_metadata()));
    addTearDown(client.close);

    final release = await client.latestWithRelay(_relay);
    expect(calls.single.uri, _relay.base.resolve('/api/app-update/latest'));
    expect(calls.single.headers['Authorization'], 'Bearer fixture-jwt');
    expect(calls.single.followRedirects, isFalse);
    expect(calls.single.receiveTimeout, const Duration(seconds: 15));
    final universal = release.apk(supportsArm64: false)!;
    final arm64 = release.apk(supportsArm64: true)!;
    expect(universal.toString(), _direct);
    expect(arm64.pathSegments.last, endsWith('arm64-v8a.apk'));
    expect(release.relayPaths[universal], _relay.base.resolve(_downloadPath));
  });

  test('legacy Dockge and signed-out checks fall back to public GitHub',
      () async {
    final calls = <RequestOptions>[];
    final client = _client(
        calls,
        (options) => options.uri.host == 'nas.local'
            ? _json({'ok': false}, status: 404)
            : _json({
                'tag_name': _tag,
                'assets': [
                  {'name': _name, 'browser_download_url': _direct}
                ],
              }));
    addTearDown(client.close);

    final release = await client.latestWithRelay(_relay);
    expect(release.universal.toString(), _direct);
    expect(release.relayFallbackReason, 'HTTP 404，请更新 Dockge');
    expect(calls.map((call) => call.uri.host), ['nas.local', 'api.github.com']);
    expect(calls.last.headers['Authorization'], isNull);
    calls.clear();
    expect((await client.latestWithRelay(null)).relayFallbackReason, isNull);
    expect(calls.single.uri.host, 'api.github.com');
  });

  test('relay keeps the configured reverse proxy prefix for both endpoints',
      () async {
    final calls = <RequestOptions>[];
    final relay =
        (base: _relay.base.replace(path: '/dockge/'), token: _relay.token);
    final client = _client(calls, (_) => _json(_metadata()));
    addTearDown(client.close);
    final release = await client.latestWithRelay(relay);
    expect(calls.single.uri.path, '/dockge/api/app-update/latest');
    expect(release.relayPaths[release.universal]?.path,
        '/dockge/api/app-update/download');
  });

  test('relay metadata cannot direct a bearer token to another origin', () {
    final invalid = _metadata(path: 'https://external.example$_downloadPath');
    expect(() => AppRelease.fromDockge(invalid, _relay.base),
        throwsFormatException);
  });

  test('download uses relay progress and falls back when the NAS serves HTML',
      () async {
    final root = await Directory.systemTemp.createTemp('dockdesk-relay-test-');
    addTearDown(() => root.delete(recursive: true));
    for (final relayWorks in [true, false]) {
      final calls = <RequestOptions>[];
      final sources = <bool>[];
      final progress = <int>[];
      final fallback = <String>[];
      final client = _client(calls, (options) {
        if (options.uri.host == 'nas.local' && !relayWorks) {
          return ResponseBody.fromString('<html>Old Dockge</html>', 200,
              headers: {
                Headers.contentTypeHeader: ['text/html']
              });
        }
        return ResponseBody.fromBytes(_apk, 200, headers: {
          Headers.contentTypeHeader: [
            'application/vnd.android.package-archive'
          ],
          Headers.contentLengthHeader: ['${_apk.length}'],
        });
      }, root: root);
      addTearDown(client.close);

      final apk = await client.downloadWithRelay(Uri.parse(_direct),
          relay: _relay,
          relayUrl: _relay.base.resolve(_downloadPath),
          onSourceChanged: sources.add,
          onRelayFallback: fallback.add,
          cancel: CancelToken(),
          onProgress: (received, _) => progress.add(received));
      expect(await apk.readAsBytes(), _apk);
      expect(progress.last, _apk.length);
      expect(sources, relayWorks ? [true] : [true, false]);
      expect(calls.first.headers['Authorization'], 'Bearer fixture-jwt');
      expect(calls.first.followRedirects, isFalse);
      if (relayWorks) {
        expect(fallback, isEmpty);
      } else {
        expect(fallback.single, contains('APK'));
        expect(calls.last.uri.host, 'github.com');
        expect(calls.last.headers['Authorization'], isNull);
      }
      expect(await Directory('${root.path}/dockdesk-updates').list().length, 1);
      await apk.parent.delete(recursive: true);
    }
  });

  test('cancelled relay downloads do not restart over GitHub', () async {
    final root =
        await Directory.systemTemp.createTemp('dockdesk-relay-cancel-');
    addTearDown(() => root.delete(recursive: true));
    final calls = <RequestOptions>[];
    final cancel = CancelToken();
    final sources = <bool>[];
    final client = _client(calls, (_) {
      cancel.cancel('cancelled by user');
      return _json({'ok': false}, status: 502);
    }, root: root);
    addTearDown(client.close);

    await expectLater(
        client.downloadWithRelay(Uri.parse(_direct),
            relay: _relay,
            relayUrl: _relay.base.resolve(_downloadPath),
            onSourceChanged: sources.add,
            cancel: cancel,
            onProgress: (_, __) {}),
        throwsA(isA<DioException>()));
    expect(calls.single.uri.host, 'nas.local');
    expect(sources, [true]);
  });
}

Map<String, Object?> _metadata({String path = _downloadPath}) => {
      'ok': true,
      'tagName': _tag,
      'version': '0.1.12',
      'releaseNotes': '## Notes',
      'assets': [
        {
          'assetName': _name,
          'directDownloadUrl': _direct,
          'downloadPath': path
        },
        if (path == _downloadPath)
          {
            'assetName': _name.replaceAll('universal', 'arm64-v8a'),
            'directDownloadUrl': _direct.replaceAll('universal', 'arm64-v8a'),
            'downloadPath': _downloadPath.replaceAll('universal', 'arm64-v8a'),
          },
      ],
    };

ResponseBody _json(Map<String, Object?> json, {int status = 200}) =>
    ResponseBody.fromString(jsonEncode(json), status, headers: {
      Headers.contentTypeHeader: ['application/json']
    });

AppUpdateClient _client(
    List<RequestOptions> calls, ResponseBody Function(RequestOptions) handle,
    {Directory? root}) {
  final dio = Dio()
    ..httpClientAdapter = _Adapter((options) {
      calls.add(options);
      return handle(options);
    });
  return AppUpdateClient(
      dio: dio, temporaryDirectory: root == null ? null : () async => root);
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.handle);
  final ResponseBody Function(RequestOptions) handle;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
          Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async =>
      handle(options);

  @override
  void close({bool force = false}) {}
}
