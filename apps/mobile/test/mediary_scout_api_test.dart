import 'package:dio/dio.dart';
import 'package:dockdesk/core/network/dio_factory.dart';
import 'package:dockdesk/core/network/network_exceptions.dart';
import 'package:dockdesk/core/storage/secure_store.dart';
import 'package:dockdesk/modules/mediary_scout/data/models/scout_activity.dart';
import 'package:dockdesk/modules/mediary_scout/data/models/scout_config.dart';
import 'package:dockdesk/modules/mediary_scout/data/models/scout_library_item.dart';
import 'package:dockdesk/modules/mediary_scout/data/models/scout_search_item.dart';
import 'package:dockdesk/modules/mediary_scout/data/scout_api_client.dart';
import 'package:dockdesk/modules/mediary_scout/presentation/widgets/scout_feedback.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

const base = 'http://scout.local:3000';

ScoutApiClient _fixture((int, Object) Function(RequestOptions options) respond,
    {String? token}) {
  final dio = DioFactory.create(base);
  dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
    final (status, data) = respond(options);
    handler.resolve(
        Response(requestOptions: options, statusCode: status, data: data));
  }));
  return ScoutApiClient(base, const SecureStore(), 'test',
      token: token, dio: dio);
}

void main() {
  test('Paused acquisitions retain the season and drive for both actions', () async {
    final client = _fixture((options) {
      if (options.method == 'GET') {
        return (200, {
          'paused': [
            {'trackedSeasonId': 'season-4', 'connectedStorageId': 'cs_2',
             'seasonLabel': '第 4 季 · 缺失第 5 集', 'message': '已暂停自动获取'}
          ]
        });
      }
      expect(options.data, {'storageId': 'cs_2'});
      expect(options.path, anyOf('/api/agent/library/season-4/retry',
          '/api/agent/library/season-4/cancel-acquisition'));
      return (200, {'status': 'ok'});
    });
    addTearDown(client.close);
    final item = (await client.activity('cs_2')).paused.single;
    expect(item.id, 'season-4');
    expect(item.step, '已暂停自动获取');
    expect(item.seasonLabel, contains('第 5 集'));
    await client.retryWork(item.id, item.storageId);
    await client.cancelAcquisition(item.id, item.storageId);
  });

  test('upcoming movie recommendations use the reservation API', () {
    final item = ScoutSearchItem.fromJson({
      'tmdbId': 42, 'mediaType': 'movie', 'title': '新片', 'reserve': true,
    });
    expect(item.acquireParameters(storageId: 'drive'), {
      'tmdbId': 42, 'type': 'movie', 'storageId': 'drive', 'reserve': true,
    });
  });


  test('discovery sends the agent token and selected drive', () async {
    final client = _fixture((options) {
      expect(options.path, '/api/agent/discover');
      expect(options.headers['Authorization'], 'Bearer test-key');
      expect(options.queryParameters, {'category': 'tv', 'page': 2, 'storageId': 'drive'});
      return (200, {'items': [{'tmdbId': 42}], 'hasMore': true});
    }, token: 'test-key');
    addTearDown(client.close);
    final result = await client.discover('tv', 2, 'drive');
    expect(result.items.single['tmdbId'], 42);
    expect(result.hasMore, isTrue);
  });


  test('metadata waits twelve seconds and bypasses cache on retry', () async {
    final calls = <RequestOptions>[];
    final client = _fixture((request) {
      calls.add(request);
      return (200, {'services': <Object>[]});
    });
    addTearDown(client.close);
    await client.metadataHealth();
    await client.metadataHealth(refresh: true);
    expect(calls.first.path, '/api/metadata-health');
    expect(calls.first.receiveTimeout, const Duration(seconds: 12));
    expect(calls.first.queryParameters, isEmpty);
    expect(calls.last.queryParameters['refresh'], 1);
  });


  test(
    'service health uses agent credentials and tolerates legacy HTML 404',
    () async {
      final client = _fixture((request) {
        expect(request.path, '/api/agent/service-health');
        expect(request.headers['Authorization'], 'Bearer agent-test');
        return (404, '<html>not found</html>');
      }, token: 'agent-test');
      addTearDown(client.close);
      expect(await client.serviceHealth(), isEmpty);
    },
  );

  test('weekly schedule sends refresh only for a manual sync', () async {
    final requests = <RequestOptions>[];
    final client = _fixture((options) {
      requests.add(options);
      return (200, {'days': <Object>[]});
    }, token: 'scout-token');
    addTearDown(client.close);
    final week = DateTime(2026, 12, 7);
    await client.librarySchedule(week, 'drive');
    await client.librarySchedule(week, 'drive', refresh: true);
    expect(requests.first.queryParameters.containsKey('refresh'), isFalse);
    expect(requests.last.path, '/api/library/schedule');
    expect(requests.last.queryParameters, containsPair('refresh', '1'));
    expect(requests.last.queryParameters, containsPair('storageId', 'drive'));
    expect(requests.last.queryParameters, containsPair('start', '2026-12-07'));
    expect(requests.last.queryParameters, containsPair('end', '2026-12-13'));
  });

  test('Parsers tolerate null or missing fields and preserve immutable data',
      () {
    final media = ScoutSearchItem.fromJson({
      'title': '月台来信',
      'anilistId': '20',
      'posterUrl': null,
      'year': null,
      'seasonNumbers': [1, null, '2', 1, -1],
    });
    expect(media.seasonNumbers, [1, 2]);
    expect(() => media.seasonNumbers.add(3), throwsUnsupportedError);
    expect(
        ScoutSearchItem.fromJson(media.copyWith(reserve: true).toJson())
            .acquireParameters(season: 1, storageId: 'cs_drive'),
        {'anilistId': 20, 'storageId': 'cs_drive', 'reserve': true});
    final library = ScoutLibraryItem.fromJson({
      'totalEpisodes': null,
      'missingAired': [null, 'S01E02']
    });
    expect(library.progress, 0);
    expect(library.statusLabel, '缺 1 集');
    final ran = ScoutActivity.fromJson(
        {'workflowRunId': 'run', 'progress': null, 'seasonNumber': 2});
    expect(ran.id, 'run');
    expect(ran.seasons, [2]);
    expect(ran.percent, isNull);
    expect(
        ScoutActivityFeed.fromJson({
          'recent': [
            null,
            {'title': '日报', 'createdAt': 'invalid'}
          ]
        }).notifications.single.createdAt,
        isNull);
  });

  testWidgets('library feedback displays a short JSON error with HTTP 500',
      (tester) async {
    final client = _fixture((options) => (
          500,
          '{"error":"database unavailable\\nserver stack"}',
        ));
    addTearDown(client.close);
    final failure = await tester.runAsync(() async {
      try {
        await client.library(null);
        return null;
      } catch (error) {
        return error;
      }
    });
    expect(failure, isA<NetworkException>());
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ScoutFeedback(error: failure)),
    ));
    expect(find.text('HTTP 500 · database unavailable'), findsOneWidget);
    expect(find.textContaining('server stack'), findsNothing);
  });

  test('Agent API keeps the search source and parses ambiguity and guidance',
      () async {
    final requests = <RequestOptions>[];
    final client = _fixture((options) {
      requests.add(options);
      return switch (options.path) {
        '/api/agent/search' => (
            200,
            {
              'items': [
                {'anilistId': 100, 'title': 'Anime', 'posterUrl': null},
                null,
              ]
            }
          ),
        '/api/agent/acquire' => (
            409,
            {
              'status': 'ambiguous',
              'candidates': [
                {'title': 'Candidate', 'tmdbId': 101, 'mediaType': 'movie'},
              ]
            }
          ),
        '/api/agent/config' => (404, {'error': 'not found'}),
        _ => (401, {'error': 'unauthorized'}),
      };
    }, token: 'agent-fixture');
    addTearDown(client.close);
    final items = await client.search('动漫', ScoutSource.anilist, type: 'movie');
    expect(items.single.anilistId, 100);
    expect(
        requests.first.queryParameters, {'query': '动漫', 'source': 'anilist'});
    expect(requests.first.headers['Authorization'], 'Bearer agent-fixture');
    final result = await client.acquire({'query': 'Candidate'});
    expect(result.status, 'ambiguous');
    expect(result.candidates.single.type, 'movie');
    await expectLater(
        client.config(),
        throwsA(isA<NetworkException>()
            .having((error) => error.message, 'guidance', contains('登录巡影'))));
    await expectLater(
        client.notifications(),
        throwsA(isA<NetworkException>()
            .having((error) => error.status, 'status', 401)));
  });

  test('Activity falls back to Agent API and filters the requested workspace',
      () async {
    final client = _fixture((options) => options.path == '/api/activity'
        ? (403, {'error': 'forbidden'})
        : (
            200,
            {
              'active': [
                {
                  'workflowRunId': 'run-1',
                  'connectedStorageId': 'cs_1',
                  'status': 'queued'
                },
                {
                  'workflowRunId': 'run-2',
                  'connectedStorageId': 'cs_2',
                  'status': 'running'
                },
              ]
            }
          ));
    addTearDown(client.close);
    final feed = await client.activity('cs_2');
    expect(feed.canManage, isFalse);
    expect(feed.active.single.id, 'run-2');
  });

  test('Config writes omit masked secrets, storages and unrecognised fields',
      () async {
    final client = _fixture((options) {
      expect(options.method, 'PUT');
      expect(options.data, {
        'qualityPreference': 'medium',
        'llm': {'modelId': 'model'}
      });
      return (
        200,
        {
          'config': {
            'qualityPreference': 'medium',
            'storages': [
              {'id': 'cs_1', 'brand': 'quark', 'name': null},
              null,
            ]
          }
        }
      );
    });
    addTearDown(client.close);
    final config = await client.updateConfig({
      'qualityPreference': 'medium',
      'llm': {'modelId': 'model', 'apiKey': '***1234'},
      'push': {'bark': '***'},
      'storages': [],
      'unrecognised': true
    });
    expect(config.quality, 'medium');
    expect(config.storages.single.label, '夸克网盘');
  });

  for (final brand in DriveBrand.values) {
    test(
        '${brand.label} QR uses its own image, poll method, and confirmation body',
        () async {
      final root = '/api/${brand.path}/qrcode';
      final start = <String, dynamic>{
        'uid': 'uid',
        'time': 1,
        'sign': 'sig',
        'qrcodeContent': 'qr-text',
        'token': 'quark-qr-token',
        'uniID': 'uni-id',
        'cookies': [
          ['original', 'cookie']
        ]
      };
      final client = _fixture((options) {
        switch (options.path) {
          case final path when path == root:
            expect(options.method, 'POST');
            return (200, {'session': start});
          case final path when path == '$root/image':
            expect(options.responseType, ResponseType.bytes);
            expect(
                options.queryParameters,
                brand == DriveBrand.pan115
                    ? {'uid': 'uid'}
                    : {'content': 'qr-text'});
            return (200, <int>[1, 2, 3]);
          case final path when path == '$root/status':
            switch (brand) {
              case DriveBrand.pan115:
                expect(options.queryParameters,
                    {'uid': 'uid', 'time': 1, 'sign': 'sig'});
                expect(options.method, 'GET');
              case DriveBrand.quark:
                expect(options.queryParameters, {'token': 'quark-qr-token'});
                expect(options.method, 'GET');
              case DriveBrand.pan123:
                expect(options.data, {'uniID': 'uni-id'});
                expect(options.method, 'POST');
              case DriveBrand.tianyi:
                expect(options.data, {'session': start});
                expect(options.method, 'POST');
            }
            return (
              200,
              {
                'status': 'confirmed',
                'serviceTicket': 'ticket',
                'token': 'pan123-token',
                'redirectUrl': 'https://cloud.189.cn/',
                'cookies': [
                  ['rotated', 'cookie']
                ]
              }
            );
          case final path when path == '$root/confirm':
            expect(options.method, 'POST');
            final body = switch (brand) {
              DriveBrand.pan115 => {
                  'session': {
                    ...start,
                    'cookies': [
                      ['rotated', 'cookie']
                    ]
                  }
                },
              DriveBrand.quark => {'serviceTicket': 'ticket'},
              DriveBrand.pan123 => {'token': 'pan123-token'},
              DriveBrand.tianyi => {
                  'redirectUrl': 'https://cloud.189.cn/',
                  'session': {
                    ...start,
                    'cookies': [
                      ['rotated', 'cookie']
                    ]
                  }
                },
            };
            expect(options.data, body);
            return (200, {'ok': true});
          default:
            return (404, {});
        }
      });
      addTearDown(client.close);
      final session = await client.startQr(brand);
      expect(session.image, [1, 2, 3]);
      final confirmed = await client.pollQr(session);
      expect(confirmed.status, 'confirmed');
      await client.confirmQr(confirmed);
    });
  }
}
