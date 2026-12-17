import 'package:dio/dio.dart';
import 'package:dockdesk/features/desktop/data/app_update.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _asset(String suffix) {
  final name = 'DockDesk-v0.1.10-$suffix.apk';
  return {
    'name': name,
    'browser_download_url':
        'https://github.com/$dockDeskReleaseRepository/releases/download/v0.1.10/$name',
  };
}

void main() {
  test('release versions compare numerically and ignore build metadata', () {
    expect(releaseVersion('v0.1.10')! > releaseVersion('0.1.9+80')!, isTrue);
    expect(releaseVersion('v0.1.10'), releaseVersion('0.1.10+99'));
    expect(
        releaseVersion('v0.1.10')! > releaseVersion('v0.1.10-rc.2')!, isTrue);
    expect(releaseVersion('v0.1.10-rc.2')! > releaseVersion('v0.1.10-rc.10')!,
        isFalse);
    expect(releaseVersion('latest'), isNull);
  });

  test('GitHub latest release keeps notes and picks the compatible APK',
      () async {
    final arm64 = _asset('arm64-v8a');
    final universal = _asset('universal');
    final dio = Dio();
    dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      expect(request.uri.toString(),
          'https://api.github.com/repos/$dockDeskReleaseRepository/releases/latest');
      handler.resolve(Response(requestOptions: request, statusCode: 200, data: {
        'tag_name': 'v0.1.10',
        'body': 'Update notes',
        'assets': [
          {
            ...arm64,
            'browser_download_url': 'https://untrusted.example/update.apk'
          },
          universal,
          arm64,
        ],
      }));
    }));
    final client = AppUpdateClient(dio: dio);
    addTearDown(client.close);
    final release = await client.latest();
    expect(release.notes, 'Update notes');
    expect(release.isNewerThan(releaseVersion('0.1.9')!), isTrue);
    expect(release.isNewerThan(releaseVersion('0.1.10')!), isFalse);
    expect(release.apk(supportsArm64: true).toString(),
        arm64['browser_download_url']);
    expect(release.apk(supportsArm64: false).toString(),
        universal['browser_download_url']);
    final universalOnly = AppRelease.fromJson({
      'tag_name': 'v0.1.10',
      'assets': [universal],
    });
    expect(universalOnly.apk(supportsArm64: true).toString(),
        universal['browser_download_url']);
  });
}
