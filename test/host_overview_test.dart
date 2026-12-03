import 'package:dio/dio.dart';
import 'package:dockdesk/core/storage/prefs_store.dart';
import 'package:dockdesk/features/desktop/data/host_notice_providers.dart';
import 'package:dockdesk/features/desktop/data/node_overview_client.dart';
import 'package:dockdesk/features/desktop/domain/system_stats.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _stats = {
  'cpuPercent': 73.2,
  'cpuCores': 8,
  'loadAvg': [1.21, .99, .85],
  'memoryPercent': 87.4,
  'memoryUsedBytes': 14000000000,
  'memoryTotalBytes': 16000000000,
  'uptimeSeconds': 76543,
};

void main() {
  test('system stats parse the Linux contract and retain only 24 points', () {
    final sample = SystemStats.fromJson(_stats);
    expect(sample.cpuPercent, 73.2);
    expect(sample.cpuCores, 8);
    expect(sample.loadAvg, 1.21);
    expect(sample.memoryPercent, 87.4);
    expect(sample.memoryUsedBytes, 14000000000);
    expect(sample.memoryTotalBytes, 16000000000);
    expect(sample.uptimeSeconds, 76543);
    final next =
        SystemStats.fromJson({..._stats, 'cpuPercent': 111, 'loadAvg': .3});
    expect(next.cpuPercent, 100);
    expect(next.loadAvg, .3);
    final history = SystemStats.append(List.filled(24, sample), next);
    expect(history, hasLength(24));
    expect(history.last, same(next));
    expect(() => history.add(sample), throwsUnsupportedError);
    expect(() => SystemStats.fromJson({..._stats, 'cpuPercent': 'NaN'}),
        throwsFormatException);
  });

  test('node endpoints send session JWT, parse notices and sync read IDs',
      () async {
    final dio = Dio();
    addTearDown(dio.close);
    final requests = <RequestOptions>[];
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      requests.add(options);
      final payload = switch (options.path) {
        '/api/system/stats' => _stats,
        '/api/notifications' => {
            'notifications': [
              {
                'id': 42,
                'source': 'scout',
                'stackName': 'home-media',
                'title': '入库',
                'body': '新增一集',
                'createdAt': '2026-12-03T06:00:00Z',
                'isRead': false
              },
              {'id': 'invalid-time', 'createdAt': 'invalid'},
              {
                'id': 'done',
                'createdAt': '2026-12-03T02:00:00Z',
                'readAt': '2026-12-03T03:00:00Z'
              },
            ]
          },
        _ => null,
      };
      handler.resolve(Response(
          requestOptions: options,
          statusCode: payload == null ? 204 : 200,
          data: payload));
    }));
    final client = RestNodeOverviewClient(dio, token: 'node-jwt');
    expect((await client.systemStats())!.uptimeSeconds, 76543);
    final notices = (await client.notifications())!;
    expect(notices, hasLength(2));
    expect(notices.first.id, 'server:42');
    expect(notices.first.source, 'mediary_scout');
    expect(notices.first.stackName, 'home-media');
    expect(notices.first.summary, '新增一集');
    expect(notices.last.read, isTrue);
    await client.markRead(['42']);
    expect(
        requests.every(
            (request) => request.headers['Authorization'] == 'Bearer node-jwt'),
        isTrue);
    expect(requests.last.method, 'POST');
    expect(requests.last.path, '/api/notifications/read');
    expect(requests.last.data, {
      'ids': ['42']
    });
  });

  test('missing API and legacy HTML return the optional-capability sentinel',
      () async {
    final dio = Dio();
    addTearDown(dio.close);
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      final stats = options.path.endsWith('/stats');
      handler.resolve(Response(
          requestOptions: options,
          statusCode: stats ? 404 : 200,
          data: stats ? null : '<!DOCTYPE html>'));
    }));
    final client = RestNodeOverviewClient(dio, token: null);
    expect(await client.systemStats(), isNull);
    expect(await client.notifications(), isNull);
  });

  test(
      'mock history varies and local read and delete mutations survive reloads',
      () async {
    SharedPreferences.setMockInitialValues({});
    final mock = MockNodeOverviewClient(now: DateTime(2026, 12, 3, 12));
    expect(mock.initialStats, hasLength(24));
    expect(mock.initialStats.map((stats) => stats.cpuPercent).toSet(),
        hasLength(24));
    final first = await mock.systemStats();
    final second = await mock.systemStats();
    expect(second.uptimeSeconds - first.uptimeSeconds, 3);
    final store = HostNoticeStore(PrefsStore());
    final notice = mock.localNotices.first;
    final delete = mock.localNotices[1];
    await Future.wait([
      store.update('one', (state) => state.markRead([notice.id])),
      store.update('one', (state) => state.delete(delete.id)),
    ]);
    final reloaded = await HostNoticeStore(PrefsStore()).load('one');
    expect(reloaded.isUnread(notice), isFalse);
    expect(reloaded.deleted, contains(delete.id));
    expect((await store.load('two')).isUnread(notice), isTrue);
  });
}
