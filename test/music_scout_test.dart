import 'dart:async';

import 'package:dockdesk/core/module/app_module_registry.dart';
import 'package:dockdesk/core/module/bound_docker_app.dart';
import 'package:dockdesk/core/network/network_exceptions.dart';
import 'package:dockdesk/modules/mediary_scout/mediary_scout_module.dart';
import 'package:dockdesk/modules/music_scout/music_api.dart';
import 'package:dockdesk/modules/music_scout/music_scout_module.dart';
import 'package:dockdesk/modules/music_scout/music_scout_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _url = 'http://music.test:3007';

class _MusicFixture extends MusicApi {
  _MusicFixture() : super(_url);
  final pending = Completer<Json>();
  final sent = <String>[];
  final deleted = <String>[];
  final retried = <String>[];
  bool removed = false;

  @override
  Future<List<String>> sources() async => ['QQMusicClient'];

  @override
  Future<List<MusicTrack>> search(String kw, String? source) async => [
        MusicTrack.fromJson({
          'token': 'first',
          'song_name': '月台回声',
          'ext': 'flac',
          'singers': '合唱团',
          'album': '归途',
          'source': 'QQMusicClient'
        }),
        MusicTrack.fromJson({
          'token': 'second',
          'song_name': '晨间散步',
          'ext': 'mp3',
          'bitrate': 320
        }),
      ];

  @override
  Future<Json> acquire(String token) {
    sent.add(token);
    return pending.future;
  }

  @override
  Future<List<MusicTrack>> library(String kw) async => [
        if (!removed)
          MusicTrack.fromJson(
              {'id': 'stored', 'song_name': '夸克收藏', 'ext': 'flac'}),
      ];

  @override
  Future<void> delete(String id) async {
    deleted.add(id);
    removed = true;
  }

  @override
  Future<List<MusicJob>> jobs() async => [
        MusicJob.fromJson({
          'id': 'job-1',
          'token': 'failed-track',
          'song_name': '下载任务',
          'status': retried.isEmpty ? 'failed' : 'queued',
          'error': retried.isEmpty ? '音源超时' : null
        })
      ];

  @override
  Future<void> retry(String id) async => retried.add(id);
}

void main() {
  test(
      'discovery gives Music Scout its own panel and supports mapped and default ports',
      () {
    const module = MusicScoutModule();
    final registry = AppModuleRegistry(const [module, MediaryScoutModule()]);
    final app = BoundDockerApp(
        stackName: 'musicdl',
        displayName: '音乐',
        host: 'nas.local',
        compose: 'QUARK_MUSIC_ROOT=MusicScout');
    expect(registry.match(app)?.id, module.id);
    expect(app.resolveEndpoint(defaultHostPort: module.defaultHostPort).baseUrl,
        'http://nas.local:3007');
    final mapped = app.copyWith(ports: [
      DockerPortMapping(
          service: 'musicdl', hostPort: 13007, containerPort: 8080)
    ]);
    expect(
        mapped
            .resolveEndpoint(
                defaultHostPort: module.defaultHostPort,
                preferredContainerPorts: module.preferredContainerPorts)
            .baseUrl,
        'http://nas.local:13007');
    expect(
        mapped
            .resolveEndpoint(
                defaultHostPort: module.defaultHostPort, manualPort: 14700)
            .baseUrl,
        'http://nas.local:14700');
  });

  testWidgets(
      'music panels keep acquisition buttons independent and confirm delete and retry',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fixture = _MusicFixture();
    addTearDown(fixture.close);
    await tester.pumpWidget(ProviderScope(
      overrides: [musicApiProvider(_url).overrideWithValue(fixture)],
      child: const MaterialApp(home: MusicScoutPage(url: _url)),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '回声');
    await tester.tap(find.byTooltip('提交音乐搜索'));
    await tester.pumpAndSettle();
    expect(find.text('FLAC'), findsOneWidget);
    expect(find.text('320K'), findsOneWidget);
    final first = find.byKey(const ValueKey('music-acquire:first'));
    final second = find.byKey(const ValueKey('music-acquire:second'));
    await tester.tap(first);
    await tester.pump();
    expect(fixture.sent, ['first']);
    expect(tester.widget<FilledButton>(first).onPressed, isNull);
    expect(tester.widget<FilledButton>(second).onPressed, isNotNull);
    fixture.pending.complete({'status': 'done'});
    await tester.pumpAndSettle();
    expect(find.text('已获取'), findsOneWidget);

    await tester.tap(find.text('音乐库'));
    await tester.pumpAndSettle();
    expect(find.text('夸克收藏'), findsOneWidget);
    await tester.tap(find.byTooltip('删除 夸克收藏'));
    await tester.pumpAndSettle();
    expect(fixture.deleted, isEmpty);
    expect(find.textContaining('夸克网盘中的音频'), findsOneWidget);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(fixture.deleted, ['stored']);
    expect(find.text('音乐库暂无匹配歌曲'), findsOneWidget);

    await tester.tap(find.text('活动'));
    await tester.pumpAndSettle();
    expect(find.textContaining('音源超时'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('music-retry:job-1')));
    await tester.pumpAndSettle();
    expect(fixture.retried, ['job-1']);
    expect(find.textContaining('排队中'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
