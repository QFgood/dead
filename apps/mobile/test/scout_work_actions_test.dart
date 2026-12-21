import 'package:dockdesk/core/widgets/dock_button.dart';
import 'dart:async';

import 'package:dockdesk/core/theme/app_colors.dart';
import 'package:dockdesk/core/network/network_exceptions.dart';
import 'package:dockdesk/modules/mediary_scout/data/models/scout_library_item.dart';
import 'package:dockdesk/modules/mediary_scout/data/models/scout_anilist_season.dart';
import 'package:dockdesk/modules/mediary_scout/data/models/scout_search_item.dart';
import 'package:dockdesk/modules/mediary_scout/data/models/scout_schedule.dart';
import 'package:dockdesk/modules/mediary_scout/data/scout_api_client.dart';
import 'package:dockdesk/modules/mediary_scout/data/scout_mock_client.dart';
import 'package:dockdesk/modules/mediary_scout/presentation/scout_providers.dart';
import 'package:dockdesk/modules/mediary_scout/presentation/tabs/scout_search_tab.dart';
import 'package:dockdesk/modules/mediary_scout/presentation/tabs/scout_library_tab.dart';
import 'package:dockdesk/modules/mediary_scout/presentation/widgets/scout_media_detail_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _instance = (url: 'http://scout.test', stack: 'scout');
final _newFilm = ScoutSearchItem.fromJson({
  'tmdbId': 21,
  'title': '旧历新篇',
  'type': 'movie',
  'libraryStatus': 'none',
  'lastSavedAt': '2026-12-05T12:00:00Z',
});
final _acquired = ScoutSearchItem.fromJson({
  'tmdbId': 22,
  'title': '已入库影片',
  'type': 'movie',
  'libraryStatus': 'acquired',
});
final _partial = ScoutLibraryItem(
  media: _acquired,
  libraryId: 'one-work',
  storageId: 'quark',
  totalEpisodes: 2,
  obtainedCount: 1,
  missingAired: ['S01E02'],
);

class _Client extends ScoutMockClient {
  final metadataChecks = <bool>[];
  Completer<List<Json>>? pendingHealth;

  @override
  Future<List<Json>> metadataHealth({bool refresh = false}) {
    metadataChecks.add(refresh);
    return pendingHealth?.future ?? super.metadataHealth(refresh: refresh);
  }

  int checks = 0;
  bool legacy = false;
  @override
  Future<List<Json>> serviceHealth() async {
    checks++;
    if (legacy) return [];
    return super.serviceHealth();
  }

  final acquireResult = Completer<ScoutResult>();
  final retryResult = Completer<Json>();
  final cleanupResult = Completer<Json>();
  (String, String?)? cleanupTarget;
  final refetchResult = Completer<Json>();
  String? retriedId, feedbackId, feedback, feedbackStorage;
  List<ScoutLibraryItem> libraryItems = [_partial];
  List<ScoutScheduleDay> scheduleDays = [];
  int scheduleRefreshes = 0;

  List<ScoutSearchItem> searchItems = [_newFilm, _acquired];
  List<ScoutAniListSeason> seasonOptions = [];
  int? seasonsLookup;
  Json? acquirePayload;

  @override
  Future<List<ScoutSearchItem>> search(String query, ScoutSource source,
          {String? type, String? storage}) async =>
      searchItems;

  @override
  Future<List<ScoutAniListSeason>> aniListSeasons(
      int anilistId, String? storage) async {
    seasonsLookup = anilistId;
    return seasonOptions;
  }

  @override
  Future<ScoutResult> acquire(Json parameters) {
    acquirePayload = parameters;
    return acquireResult.future;
  }

  @override
  Future<List<ScoutLibraryItem>> library(String? storage) async => libraryItems;

  @override
  Future<List<ScoutScheduleDay>> librarySchedule(
      DateTime start, String? storage,
      {bool refresh = false}) async {
    if (refresh) scheduleRefreshes++;
    return scheduleDays;
  }

  @override
  Future<Json> cleanupWork(String id, String? storage) {
    cleanupTarget = (id, storage);
    return cleanupResult.future;
  }

  @override
  Future<Json> retryWork(String id, String? storage) {
    retriedId = id;
    return retryResult.future;
  }

  @override
  Future<Json> refetchWork(String id, String? storage, String message) {
    feedbackId = id;
    feedbackStorage = storage;
    feedback = message;
    return refetchResult.future;
  }
}

Future<void> _mount(WidgetTester tester, _Client client, Widget body,
    {bool resetPrefs = true}) async {
  if (resetPrefs) SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      scoutClientProvider(_instance).overrideWith((_) async => client)
    ],
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: body,
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  test('预约日期经过缓存和复制后保留，已开播项目沿用进度', () {
    final item = ScoutLibraryItem.fromJson({
      'title': '续季',
      'seasonReleaseStatus': 'upcoming',
      'releaseDate': '2027-04-03',
    });
    expect(ScoutLibraryItem.fromJson(item.copyWith().toJson()).librarySubtitle,
        '预约中 · 预计 2027-04-03');
    expect(_partial.librarySubtitle, '缺 1 集 · 1/2');
    expect(ScoutLibraryItem.fromJson({
      'title': '暂无日期',
      'status': 'reserved',
      'releaseDate': '  ',
    }).librarySubtitle, '预约中 · 待定档');
  });

  testWidgets('预约列表和网格展示完整日期、年份或待定档，不展示空进度',
      (tester) async {
    final client = _Client()
      ..libraryItems = [
        for (final date in ['2027-04-03', '2027', null])
          ScoutLibraryItem.fromJson({
            'title': '预约作品$date',
            if (date != null) 'releaseDate': date,
            if (date == '2027') 'status': 'reserved' else 'releaseStatus': 'upcoming',
          }),
      ];
    await _mount(tester, client,
        Scaffold(body: ScoutLibraryTab(instance: _instance, settings: () {})));
    const dates = ['预计 2027-04-03', '预计 2027', '待定档'];
    for (final date in dates) {
      expect(find.text('预约中 · $date'), findsOneWidget);
    }
    expect(find.textContaining('0/0'), findsNothing);
    await tester.tap(find.byTooltip('切换网格'));
    await tester.pumpAndSettle();
    expect(find.text('预约中'), findsNWidgets(3));
    for (final date in dates) {
      expect(find.text(date), findsOneWidget);
    }
    expect(find.text('0 / 0'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });


  testWidgets('预约季与追更互斥，窄屏可筛选已完结作品的预约续季', (tester) async {
    final series = ScoutSearchItem(title: '多季作品', tmdbId: 11);
    final client = _Client()
      ..libraryItems = [
        ScoutLibraryItem(
            media: series, seasonNumber: 1, totalEpisodes: 6, obtainedCount: 6),
        ScoutLibraryItem(
            media: series,
            seasonNumber: 2,
            seasonReleaseStatus: ScoutReleaseStatus.upcoming),
        ScoutLibraryItem(
            media: ScoutSearchItem(title: '已预订电影', tmdbId: 12, type: 'movie'),
            status: 'reserved'),
        ScoutLibraryItem(
            media: ScoutSearchItem(title: '连载剧集', tmdbId: 13),
            totalEpisodes: 12,
            obtainedCount: 3),
        _partial,
      ];
    await _mount(tester, client,
        Scaffold(body: ScoutLibraryTab(instance: _instance, settings: () {})));
    tester.view.physicalSize = const Size(320, 740);
    await tester.pumpAndSettle();
    expect(find.text('全部'), findsNWidgets(2));
    expect(find.text('全部状态'), findsNothing);
    final row = tester.getCenter(find.text('全部').last).dy;
    for (final label in ['已完结', '追更中', '有缺集', '已预约']) {
      expect(tester.getCenter(find.text(label)).dy, closeTo(row, 1));
    }
    await tester.tap(find.text('已预约'));
    await tester.pumpAndSettle();
    expect(find.text('多季作品'), findsOneWidget);
    expect(find.text('已预订电影'), findsOneWidget);
    expect(find.text('连载剧集'), findsNothing);
    expect(find.text(_partial.media.title), findsNothing);

    await tester.tap(find.text('追更中'));
    await tester.pumpAndSettle();
    expect(find.text('多季作品'), findsNothing);
    expect(find.text('已预订电影'), findsNothing);
    expect(find.text('连载剧集'), findsOneWidget);
    expect(find.text(_partial.media.title), findsNothing);
  });


  testWidgets('upcoming anime shows dates and reserves without a score or season picker',
      (tester) async {
    final client = _Client();
    await _mount(tester, client,
        Scaffold(body: ScoutSearchTab(instance: _instance, settings: () {})));
    await tester.tap(find.text('影视推荐 · 卡片发现'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('动漫'));
    await tester.pumpAndSettle();
    final year = DateTime.now().year + 1;
    expect(find.text('$year-04-02').hitTestable(), findsOneWidget);
    expect(find.text('暂无评分'), findsNothing);
    expect(find.textContaining('★ AniList'), findsNothing);
    await tester.drag(find.byKey(const ValueKey('discover-deck')), const Offset(-210, 0));
    await tester.pumpAndSettle();
    expect(find.text('$year 春').hitTestable(), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '预定').hitTestable());
    await tester.pump();
    expect(client.acquirePayload?['reserve'], isTrue);
    expect(client.acquirePayload?['anilistId'], isNotNull);
    client.acquireResult.complete((status: 'reserved', message: '成功', candidates: <ScoutSearchItem>[]));
    await tester.pumpAndSettle();
    expect(find.text('已预定').hitTestable(), findsOneWidget);
  });

  testWidgets('discovery swipes either way, remembers tabs and queues once',
      (tester) async {
    final client = _Client();
    await _mount(tester, client,
        Scaffold(body: ScoutSearchTab(instance: _instance, settings: () {})));
    await tester.tap(find.text('影视推荐 · 卡片发现'));
    await tester.pumpAndSettle();
    expect(find.text('🍅 92% · ⭐ 8.2'), findsOneWidget);
    final deck = find.byKey(const ValueKey('discover-deck'));
    await tester.drag(deck, const Offset(-210, 0));
    await tester.pumpAndSettle();
    expect(find.text('沙海信标 · 2'), findsOneWidget);
    expect(find.text('⭐ TMDB 8.2').hitTestable(), findsOneWidget);
    await tester.drag(deck, const Offset(210, 0));
    await tester.pumpAndSettle();
    expect(find.text('沙海信标 · 3'), findsOneWidget);
    for (final tab in ['剧集', '动漫', '电影']) {
      await tester.tap(find.bySemanticsLabel(tab));
      await tester.pumpAndSettle();
      final title = tab == '动漫' ? 'AniList · 即将上映新番' : 'TMDB · 近期高分$tab';
      expect(find.text(title), findsOneWidget);
      if (tab == '剧集') expect(find.text('潮汐档案 · 1'), findsOneWidget);
    }
    expect(find.text('沙海信标 · 3'), findsOneWidget);
    await tester.tap(find.text('沙海信标 · 3'));
    await tester.pumpAndSettle();
    expect(find.text('作品详情'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    final action = find.widgetWithText(FilledButton, '一键获取').hitTestable();
    expect(tester.getSize(action).width, greaterThan(300));
    await tester.tap(action);
    await tester.pump();
    expect(find.text('获取中...'), findsOneWidget);
    expect(client.acquirePayload?['tmdbId'], 10102);
    client.acquireResult.complete((status:'requested',message:'已提交',candidates:<ScoutSearchItem>[]));
    await tester.pumpAndSettle();
    expect(find.text('已加入队列'), findsOneWidget);
    await tester.tap(find.byTooltip('退出推荐'));
    await tester.pumpAndSettle();
    expect(find.text('影视推荐 · 卡片发现'), findsOneWidget);
  });


  testWidgets('metadata keeps the healthy source visible and retries independently',
      (tester) async {
    final client = _Client()..pendingHealth = Completer<List<Json>>();
    await _mount(tester, client,
        Scaffold(body: ScoutSearchTab(instance: _instance, settings: () {})));
    expect(find.text('检测中...'), findsOneWidget);
    client.pendingHealth!.complete([
      {'service': 'TMDB', 'ok': false, 'latencyMs': 5000, 'error': '连接超时'},
      {'service': 'AniList', 'ok': true, 'latencyMs': 123},
    ]);
    await tester.pumpAndSettle();
    final colors = AppColors.of(tester.element(find.text('元数据连接')));
    Color? dot(String key) =>
        tester.widget<Icon>(find.byKey(ValueKey('service-$key'))).color;
    expect(dot('TMDB'), colors.statusError);
    expect(dot('AniList'), colors.statusRunning);
    expect(find.text('AniList 123 ms'), findsOneWidget);
    await tester.tap(find.text('TMDB 超时'));
    await tester.pumpAndSettle();
    expect(find.text('连接超时'), findsOneWidget);
    client.pendingHealth = Completer<List<Json>>();
    await tester.tap(find.text('AniList 123 ms'));
    await tester.pumpAndSettle();
    expect(find.text('检测中...'), findsOneWidget);
    expect(client.metadataChecks, [false, true]);
    expect(client.checks, 1);
    client.pendingHealth!.complete([
      {'service': 'TMDB', 'ok': true, 'latencyMs': 1200},
      {'service': 'AniList', 'ok': true, 'latencyMs': 124},
    ]);
    await tester.pumpAndSettle();
    expect(find.text('TMDB 1200 ms'), findsOneWidget);
  });


  testWidgets(
      'weekly schedule follows swipes and restores the filtered library',
      (tester) async {
    final today = DateTime.now();
    final yesterday = scoutScheduleDay(today, -1);
    final tomorrow = scoutScheduleDay(today, 1);
    const libraryId = 'schedule-work';
    final show = ScoutLibraryItem(
        media: ScoutSearchItem(title: '剧集甲', tmdbId: 71),
        libraryId: libraryId,
        storageId: 'quark',
        totalEpisodes: 5,
        obtainedCount: 3);
    ScoutScheduleItem item(DateTime date, {required bool aniList}) =>
        ScoutScheduleItem(
            title: aniList ? '动漫乙' : show.media.title,
            workId: 'tmdb_tv_71',
            libraryId: libraryId,
            storageId: 'quark',
            seasonNumber: 1,
            episodeNumber: 5,
            episodeCode: 'S01E05',
            airDate: scoutScheduleDate(date),
            metadataSource: aniList ? 'anilist' : 'tmdb',
            airTime: aniList ? '23:30' : '',
            episodeTitle: aniList ? '' : '第五月台',
            obtained: !aniList);
    final client = _Client()
      ..libraryItems = [_partial, show]
      ..scheduleDays = [
        ScoutScheduleDay(
            date: scoutScheduleDate(yesterday),
            items: [item(yesterday, aniList: true)]),
        ScoutScheduleDay(
            date: scoutScheduleDate(today),
            items: [item(today, aniList: false)]),
      ];
    await _mount(tester, client,
        Scaffold(body: ScoutLibraryTab(instance: _instance, settings: () {})));
    await tester.enterText(find.byType(TextField), _partial.media.title);
    await tester.tap(find.text('电影'));
    await tester.tap(find.text('有缺集'));
    await tester.pumpAndSettle();
    final switchView = find.byKey(const ValueKey('scout-library-section'));
    await tester
        .tap(find.descendant(of: switchView, matching: find.text('追剧表')));
    await tester.pumpAndSettle();

    bool? selected(DateTime day) => tester
        .widget<Semantics>(find
            .byKey(ValueKey('scout-schedule-date-${scoutScheduleDate(day)}')))
        .properties
        .selected;
    final pages = find.byKey(const ValueKey('scout-schedule-pages'));
    expect(selected(today), isTrue);
    expect(find.text('TMDB'), findsOneWidget);
    expect(find.text('今日更新'), findsOneWidget);
    expect(find.text('第五月台'), findsOneWidget);
    final heroes = tester
        .widgetList<Hero>(find.byType(Hero))
        .map((hero) => hero.tag)
        .toList();
    expect(heroes, isNotEmpty);
    expect(heroes.toSet(), hasLength(heroes.length));
    await tester.tap(find.text(show.media.title));
    await tester.pumpAndSettle();
    expect(find.text('作品详情'), findsOneWidget);
    expect(
        tester
            .widgetList<Hero>(find.byType(Hero))
            .any((hero) => heroes.contains(hero.tag)),
        isTrue);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.fling(pages, const Offset(300, 0), 500);
    await tester.pumpAndSettle();
    expect(selected(yesterday), isTrue);
    expect(find.text('AniList'), findsOneWidget);
    expect(find.text('23:30'), findsOneWidget);
    await tester.tap(find.text('回今天'));
    await tester.pumpAndSettle();
    expect(selected(today), isTrue);
    await tester.fling(pages, const Offset(-300, 0), 500);
    await tester.pumpAndSettle();
    expect(selected(tomorrow), isTrue);
    expect(find.text('当天没有剧集更新'), findsOneWidget);
    client.scheduleDays = [
      ScoutScheduleDay(
        date: scoutScheduleDate(tomorrow),
        items: [item(tomorrow, aniList: true)],
      )
    ];
    await tester.drag(pages, const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(client.scheduleRefreshes, 1);
    expect(selected(tomorrow), isTrue);
    expect(find.text('AniList'), findsOneWidget);
    await tester.tap(find.byTooltip('上周'));
    await tester.pumpAndSettle();
    expect(selected(scoutScheduleDay(tomorrow, -7)), isTrue);
    await tester
        .tap(find.descendant(of: switchView, matching: find.text('媒体库')));
    await tester.pumpAndSettle();
    expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text ??
            tester
                .widget<EditableText>(find.byType(EditableText))
                .controller
                .text,
        _partial.media.title);
    for (final label in ['电影', '有缺集']) {
      final segment =
          find.ancestor(of: find.text(label), matching: find.byType(Semantics));
      expect(
          tester
              .widgetList<Semantics>(segment)
              .any((node) => node.properties.selected == true),
          isTrue);
    }
    expect(find.widgetWithText(ListTile, _partial.media.title), findsOneWidget);
    expect(find.text(show.media.title), findsNothing);
    expect(find.byTooltip('切换网格'), findsOneWidget);
  });

  testWidgets('media library starts as a list and remembers a selected grid',
      (tester) async {
    final client = _Client();
    final screen =
        Scaffold(body: ScoutLibraryTab(instance: _instance, settings: () {}));
    await _mount(tester, client, screen);
    expect(find.byTooltip('切换网格'), findsOneWidget);
    expect(find.byType(SliverGrid), findsNothing);
    expect(find.widgetWithText(ListTile, _partial.media.title), findsOneWidget);

    await tester.tap(find.byTooltip('切换网格'));
    await tester.pumpAndSettle();
    expect(find.byType(SliverGrid), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await _mount(tester, client, screen, resetPrefs: false);
    expect(find.byTooltip('切换列表'), findsOneWidget);
    expect(find.byType(SliverGrid), findsOneWidget);
  });

  testWidgets(
      'a future reservation is upcoming and cannot send replacement feedback',
      (tester) async {
    final client = _Client();
    final reserved = ScoutLibraryItem.fromJson({
      ..._partial.toJson(),
      'releaseStatus': 'upcoming',
      'seasonReleaseStatus': 'upcoming',
      'status': 'completed',
      'acquisitionStatus': 'reserved',
      'obtainedCount': 0,
      'totalEpisodes': 1,
      'missingAired': <String>[],
    });
    client.libraryItems = [reserved];
    await _mount(
        tester,
        client,
        ScoutMediaDetailPage(
            instance: _instance, items: [reserved], heroTag: 'reserved'));
    expect(find.text('未上映 / 预约中'), findsWidgets);
    expect(find.text('已完结'), findsNothing);
    expect(find.text('向 Agent 反馈问题 / 重新获取'), findsNothing);
    expect(find.text('预计清理：未完整获取，暂不计算'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('手动清理'), 160,
        scrollable: find
            .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable))
            .first);
    expect(find.text('手动清理'), findsOneWidget);
  });

  testWidgets(
      'manual cleanup requires confirmation then refreshes on return to the library',
      (tester) async {
    final client = _Client();
    final item = _partial;
    client.libraryItems = [item];
    var returned = false;
    await _mount(
        tester,
        client,
        Scaffold(
            body: Builder(
          builder: (context) => TextButton(
              onPressed: () =>
                  Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => ScoutMediaDetailPage(
                        instance: _instance,
                        items: [item],
                        heroTag: 'manual',
                        onCleaned: () => returned = true),
                  )),
              child: const Text('查看媒体库作品')),
        )));
    await tester.tap(find.text('查看媒体库作品'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('手动清理'), 160,
        scrollable: find
            .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable))
            .first);
    await tester.tap(find.text('手动清理'));
    await tester.pumpAndSettle();
    expect(find.text('确认手动清理？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(client.cleanupTarget, isNull);
    await tester.tap(find.text('手动清理'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认清理'));
    await tester.pumpAndSettle();
    expect(client.cleanupTarget, ('one-work', 'quark'));
    expect(find.text('正在清理…'), findsOneWidget);
    client.libraryItems = [];
    client.cleanupResult.complete({'status': 'cleaned'});
    await tester.pumpAndSettle();
    expect(returned, isTrue);
    expect(find.text('查看媒体库作品'), findsOneWidget);
    expect(find.text('清理完成，已移出媒体库。'), findsOneWidget);
  });

  testWidgets('detail shows the dates and remaining days from Scout',
      (tester) async {
    final client = _Client();
    final complete = ScoutLibraryItem.fromJson({
      ..._partial.toJson(),
      'completedAt': '2026-12-04T16:00:00Z',
      'scheduledCleanupAt': '2027-01-03T16:00:00Z',
      'cleanupRemainingDays': 30,
    });
    client.libraryItems = [complete];
    await _mount(
        tester,
        client,
        ScoutMediaDetailPage(
            instance: _instance, items: [complete], heroTag: 'dates'));
    expect(find.text('完整获取时间：2026-12-05'), findsOneWidget);
    expect(find.text('预计清理日期：2027-01-04（剩余 30 天）'), findsOneWidget);
  });

  testWidgets('service health shows three states, error details and refresh', (
    tester,
  ) async {
    final client = _Client();
    await _mount(
      tester,
      client,
      Scaffold(
        body: ScoutSearchTab(instance: _instance, settings: () {}),
      ),
    );
    final title = find.text('API 连接');
    final colors = AppColors.of(tester.element(title));
    Color? dot(String key) =>
        tester.widget<Icon>(find.byKey(ValueKey('service-$key'))).color;
    expect(dot('pansou'), colors.statusRunning);
    expect(dot('subtitle'), colors.statusError);
    expect(dot('agent'), colors.textSecondary);
    expect(dot('omdb'), colors.statusRunning);
    expect(find.text('OMDb API'), findsOneWidget);
    expect(find.text('Agent API (未配置)'), findsOneWidget);
    await tester.tap(find.text('字幕 API'));
    await tester.pumpAndSettle();
    expect(find.text('HTTP 502'), findsOneWidget);
    expect(client.checks, 1);
    await tester.tap(find.text('PanSou'));
    await tester.pumpAndSettle();
    expect(client.checks, 2);
  });

  testWidgets('legacy backend hides API card and leaves search available', (
    tester,
  ) async {
    await _mount(
      tester,
      _Client()..legacy = true,
      Scaffold(
        body: ScoutSearchTab(instance: _instance, settings: () {}),
      ),
    );
    expect(find.text('API 连接'), findsNothing);
    expect(find.text('元数据连接'), findsOneWidget);
    expect(find.byTooltip('提交搜索'), findsOneWidget);
  });

  testWidgets('search shows saved history and only the submitted card spins',
      (tester) async {
    final client = _Client();
    await _mount(tester, client,
        Scaffold(body: ScoutSearchTab(instance: _instance, settings: () {})));
    await tester.enterText(find.byType(TextField), '影片');
    await tester.tap(find.byTooltip('提交搜索'));
    await tester.pumpAndSettle();
    final green = find.byKey(ValueKey('acquire:${_newFilm.key}'));
    final gray = find.byKey(ValueKey('acquire:${_acquired.key}'));
    Color? color(Finder button) =>
        tester.widget<DockPrimaryButton>(button).style?.backgroundColor?.resolve({});
    expect(color(green), const Color(0xFF15803D));
    expect(color(gray), const Color(0xFF26262A));
    expect(find.text('上次保存 2026-12-05'), findsOneWidget);
    expect(tester.getTopRight(find.text('上次保存 2026-12-05')).dx,
        greaterThan(tester.getTopRight(find.text('旧历新篇')).dx));
    await tester.tap(green);
    await tester.pump();
    expect(
        find.descendant(
            of: green, matching: find.byType(CircularProgressIndicator)),
        findsOneWidget);
    expect(
        find.descendant(of: gray, matching: find.text('已获取')), findsOneWidget);
    expect(tester.widget<DockPrimaryButton>(gray).onPressed, isNotNull);
    client.acquireResult.complete(
        (status: 'requested', candidates: <ScoutSearchItem>[], message: ''));
    await tester.pumpAndSettle();
    expect(find.descendant(of: green, matching: find.text('正在获取...')),
        findsOneWidget);
    await tester.tap(gray);
    await tester.pumpAndSettle();
    expect(find.text('作品详情'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'AniList mainline opens the season picker and submits one selected season batch',
      (tester) async {
    final item = ScoutSearchItem.fromJson({
      'anilistId': 128712,
      'title': '侦探已死',
      'type': 'anime',
      'format': 'TV',
      'seasonCount': 2,
      'episodeCount': 12,
      'libraryStatus': 'missing',
    });
    final client = _Client()
      ..searchItems = [item]
      ..seasonOptions = const [
        ScoutAniListSeason(
            seasonNumber: 1, anilistId: 128712, title: '侦探已死', obtained: true),
        ScoutAniListSeason(
            seasonNumber: 2, anilistId: 152677, title: '侦探已死 第二季'),
      ];
    await _mount(tester, client,
        Scaffold(body: ScoutSearchTab(instance: _instance, settings: () {})));
    await tester.tap(find.text('AniList'));
    await tester.enterText(find.byType(TextField), '侦探已死');
    await tester.tap(find.byTooltip('提交搜索'));
    await tester.pumpAndSettle();
    expect(find.text('2 季'), findsOneWidget);
    expect(find.text('12 集'), findsNothing);
    expect(find.text('选季获取'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('acquire:${item.key}')));
    await tester.pumpAndSettle();
    expect(client.seasonsLookup, 128712);
    expect(find.text('选择季度'), findsOneWidget);
    expect(find.text('第 1 季 · 已获取'), findsOneWidget);
    expect(client.acquirePayload, isNull);
    await tester.tap(find.text('第 2 季'));
    await tester.tap(find.text('确认获取'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(client.acquirePayload, containsPair('anilistId', 128712));
    expect(client.acquirePayload, containsPair('seasons', [2]));
    client.acquireResult.complete((
      status: 'requested',
      candidates: const <ScoutSearchItem>[],
      message: '已加入队列'
    ));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('an acquired AniList series still opens the season picker',
      (tester) async {
    final client = _Client()
      ..searchItems = [
        ScoutSearchItem(
            anilistId: 128712,
            title: '侦探已死',
            type: 'anime',
            format: 'TV',
            seasonCount: 2,
            libraryStatus: ScoutLibraryStatus.acquired),
      ]
      ..seasonOptions = const [
        ScoutAniListSeason(
            seasonNumber: 1, anilistId: 128712, title: '侦探已死', obtained: true),
        ScoutAniListSeason(
            seasonNumber: 2,
            anilistId: 152677,
            title: '侦探已死 第二季',
            obtained: true),
      ];
    await _mount(tester, client,
        Scaffold(body: ScoutSearchTab(instance: _instance, settings: () {})));
    await tester.tap(find.text('AniList'));
    await tester.enterText(find.byType(TextField), '侦探已死');
    await tester.tap(find.byTooltip('提交搜索'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('已获取'));
    await tester.pumpAndSettle();
    expect(find.text('选择季度'), findsOneWidget);
    expect(find.text('第 2 季 · 已获取'), findsOneWidget);
    expect(client.acquirePayload, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('detail submits a scoped retry and sends Chip feedback to Agent',
      (tester) async {
    final client = _Client();
    await _mount(
        tester,
        client,
        ScoutMediaDetailPage(
            instance: _instance, items: [_partial], heroTag: 'work'));
    expect(find.text('预计清理：未完整获取，暂不计算'), findsOneWidget);
    await tester.tap(find.text('一键重试'));
    await tester.pump();
    expect(client.retriedId, 'one-work');
    expect(find.text('重试中...'), findsOneWidget);
    client.retryResult.complete({'status': 'queued', 'message': '已入补缺队列'});
    await tester.pumpAndSettle();
    expect(find.text('已入补缺队列'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    final chip = find.widgetWithText(ActionChip, '无中字');
    await tester.scrollUntilVisible(chip, 240,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller?.text,
        '无中字');
    final send = find.text('发送给 Agent 重新获取');
    await tester.scrollUntilVisible(send, 180,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(send);
    await tester.pump();
    expect(find.text('发送中...'), findsOneWidget);
    expect((client.feedbackId, client.feedbackStorage, client.feedback),
        ('one-work', 'quark', '无中字'));
    client.refetchResult.complete({'status': 'queued', 'message': 'Agent 已入队'});
    await tester.pumpAndSettle();
    expect(find.text('Agent 已入队'), findsOneWidget);
  });
}
