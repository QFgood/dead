import 'package:flutter/services.dart';

import '../../../core/network/network_exceptions.dart';
import 'models/scout_activity.dart';
import 'models/scout_anilist_season.dart';
import 'models/scout_config.dart';
import 'models/scout_library_item.dart';
import 'models/scout_schedule.dart';
import 'models/scout_search_item.dart';
import 'scout_api_client.dart';

class ScoutMockClient implements ScoutClient {
  ScoutMockClient() {
    _library.addAll([
      ScoutLibraryItem(
          media: _film,
          seasonNumber: 0,
          totalEpisodes: 1,
          obtainedCount: 1,
          status: 'completed',
          storageId: 'cs_115'),
      ScoutLibraryItem(
          media: _show,
          seasonNumber: 1,
          totalEpisodes: 8,
          obtainedCount: 6,
          missingAired: ['S01E07', 'S01E08'],
          storageId: 'cs_115'),
      ScoutLibraryItem(
          media: _show,
          seasonNumber: 2,
          totalEpisodes: 6,
          obtainedCount: 2,
          storageId: 'cs_115'),
      ScoutLibraryItem(
          media: _anime,
          seasonNumber: 1,
          totalEpisodes: 12,
          obtainedCount: 5,
          missingAired: ['S01E06'],
          storageId: 'cs_quark',
          releaseStatus: ScoutReleaseStatus.airing,
          seasonReleaseStatus: ScoutReleaseStatus.airing,
          canManualCleanup: true),
    ]);
    final now = DateTime.now();
    _notifications.addAll([
      ScoutNotification(
          id: 'n1', title: '沙海信标已获取', body: '已完成入库，115 网盘可播放。', createdAt: now),
      ScoutNotification(
          id: 'n2',
          title: '潮汐档案巡检日报',
          body: '检测到 2 集待补齐。',
          createdAt: now.subtract(const Duration(days: 1))),
      ScoutNotification(
          id: 'n3',
          title: 'AniList 元数据已同步',
          body: '月台来信更新至第 6 集。',
          createdAt: now.subtract(const Duration(days: 2))),
    ]);
  }

  static final _film = ScoutSearchItem(
      tmdbId: 101,
      title: '沙海信标',
      originalTitle: 'Signal in the Dunes',
      type: 'movie',
      year: 2024,
      overview: '在废弃的沙漠观测站，一位工程师收到来自地平线外的信号。',
      poster: 'assets/scout/sand.jpg');
  static final _show = ScoutSearchItem(
      tmdbId: 102,
      title: '潮汐档案',
      originalTitle: 'The Tide Archive',
      year: 2025,
      seasonNumbers: [1, 2, 3],
      overview: '沿海小镇的旧档案记录着一场逐年重复的潮汐。',
      poster: 'assets/scout/tide.jpg');
  static final _anime = ScoutSearchItem(
      anilistId: 201,
      type: 'anime',
      format: 'TV',
      title: '月台来信',
      originalTitle: 'Letters from the Platform',
      year: 2025,
      episodeCount: 12,
      overview: '每逢满月，午夜末班列车都会送来一封没有寄件人的信。',
      poster: 'assets/scout/moon.jpg');
  static final _reserve = _anime.copyWith(
      anilistId: 202, title: '月台来信：远行篇', year: 2027, reserve: true);

  final _library = <ScoutLibraryItem>[];
  final _notifications = <ScoutNotification>[];
  final _active = [
    ScoutActivity(
        id: 'active-1',
        title: '潮汐档案',
        status: 'running',
        seasons: [1],
        storageId: 'cs_115',
        percent: 36,
        step: '正在校验 115 网盘文件…'),
    ScoutActivity(
        id: 'queued-1',
        title: '沙海信标 · 备用版本',
        status: 'queued',
        storageId: 'cs_115',
        position: 1,
        missing: 1),
    ScoutActivity(
        id: 'active-2',
        title: '月台来信',
        status: 'running',
        seasons: [1],
        storageId: 'cs_quark',
        percent: 52,
        step: '正在扫描夸克网盘目录…'),
  ];
  final _recent = [
    ScoutActivity(
        id: 'failed-1',
        title: '潮汐档案 · 修复任务',
        status: 'failed',
        storageId: 'cs_115'),
    ScoutActivity(
        id: 'done-1',
        title: '月台来信 · 整理',
        status: 'completed',
        storageId: 'cs_quark'),
  ];
  ScoutConfig _config = ScoutConfig(
      quality: 'high',
      language: 'zh-CN',
      sweepTime: '03:00',
      storages: const [
        ScoutStorage(id: 'cs_115', brand: '115', name: '115 网盘'),
        ScoutStorage(id: 'cs_quark', brand: 'quark', name: '夸克网盘')
      ]);
  bool _cookie = false;
  int _next = 0;

  @override
  bool get isMock => true;
  @override
  bool get hasToken => true;
  @override
  Future<void> saveToken(String token) async {}
  @override
  Future<bool> hasCookie() async => _cookie;
  @override
  Future<Json> health() async => {'status': 'ok'};
  @override
  Future<Json> bootstrap() async =>
      {'singleUser': true, 'remote': false, 'passwordSet': false};
  @override
  Future<void> login(String username, String password) async => _cookie = true;

  @override
  Future<List<ScoutSearchItem>> search(String query, ScoutSource source,
      {String? type, String? storage}) async {
    final seed =
        source == ScoutSource.tmdb ? [_film, _show] : [_anime, _reserve];
    final matches = seed
        .where((item) => [item.title, item.originalTitle]
            .any((title) => title.toLowerCase().contains(query.toLowerCase())))
        .toList();
    return (matches.isEmpty ? seed : matches)
        .where((item) => type == null || item.type == type)
        .map((item) => item == _film && (storage == null || storage == 'cs_115')
            ? item.copyWith(
                libraryStatus: ScoutLibraryStatus.acquired,
                lastSavedAt: DateTime.now().subtract(const Duration(days: 7)))
            : item)
        .toList();
  }

  @override
  Future<List<ScoutAniListSeason>> aniListSeasons(
          int anilistId, String? storage) async =>
      anilistId == 201 || anilistId == 202
          ? [
              ScoutAniListSeason(
                  seasonNumber: 1,
                  anilistId: 201,
                  title: _anime.title,
                  episodeCount: _anime.episodeCount,
                  tracked: storage == null || storage == 'cs_quark'),
              ScoutAniListSeason(
                  seasonNumber: 2,
                  anilistId: 202,
                  title: _reserve.title,
                  episodeCount: _reserve.episodeCount),
            ]
          : const [];

  final _discoveries = <int, ScoutSearchItem>{};

  @override
  Future<DiscoverBatch> discover(String category, int page, String? storage) async {
    final template = switch (category) {
      'tv' => _show, 'anime' => _anime, _ => _film
    };
    final items = <Json>[];
    for (var i = 0; i < 5; i++) {
      final index = (page - 1) * 5 + i;
      final id = (template.tmdbId ?? template.anilistId!) * 100 + index;
      final year = DateTime.now().year + 1;
      final media = template.copyWith(
          reserve: category == 'anime',
          year: category == 'anime' ? year : template.year,
          title: '${template.title} · ${index + 1}',
          tmdbId: category == 'anime' ? null : id,
          anilistId: category == 'anime' ? id : null);
      _discoveries[id] = media;
      items.add({
        ...media.toJson(),
        'genres': ['冒险', '剧情'],
        if (category == 'movie') 'runtime': 116,
        if (category == 'tv') 'seasonCount': 3,
        if (category == 'anime') ...{
          'anilistScore': null,
          'season': 'SPRING',
          if (index == 0) 'releaseDate': '$year-04-02',
        } else
          'tmdbScore': 8.2,
        if (category == 'movie' && index == 0) 'rottenTomatoes': '92%',
      });
    }
    return (items: items, hasMore: page < 3);
  }

  @override
  Future<ScoutResult> acquire(Json parameters) async {
    if (parameters['query'] != null) {
      return (
        status: 'ambiguous',
        message: '请选择作品',
        candidates: [_film, _show]
      );
    }
    final id = parameters['anilistId'] ?? parameters['tmdbId'];
    final media = [_film, _show, _anime, _reserve].firstWhere(
        (item) => item.anilistId == id || item.tmdbId == id,
        orElse: () => _discoveries[id] ?? _show);
    final storage =
        parameters['storageId'] as String? ?? _config.storages.first.id;
    final season = jsonInt(parameters['season']);
    final reserved = parameters['reserve'] == true;
    _active.add(ScoutActivity(
        id: 'queued-${++_next + 100}',
        title: media.title,
        status: 'queued',
        position: _active.where((item) => item.queued).length + 1,
        seasons: parameters['seasons'] == 'all'
            ? [1, 2]
            : (parameters['seasons'] is List
                ? jsonList(parameters['seasons']).whereType<int>().toList()
                : [if (season != null) season]),
        storageId: storage,
        missing: 1));
    _notifications.insert(
        0,
        ScoutNotification(
            id: 'new-$_next',
            title: '${media.title}${reserved ? '已预定' : '已加入队列'}',
            body:
                '工作区：${_config.storages.where((item) => item.id == storage).firstOrNull?.label ?? storage}',
            createdAt: DateTime.now()));
    return (
      status: reserved ? 'reserved' : 'requested',
      message: reserved ? '已预定作品' : '已加入获取队列',
      candidates: const <ScoutSearchItem>[]
    );
  }

  @override
  Future<List<ScoutLibraryItem>> library(String? storage) async => _library
      .where((item) => storage == null || item.storageId == storage)
      .map((item) => item.copyWith(
          libraryId: '${item.media.key}/${item.seasonNumber ?? 0}'))
      .toList();

  @override
  Future<List<ScoutScheduleDay>> librarySchedule(
      DateTime start, String? storage,
      {bool refresh = false}) async {
    final shows = (await library(storage))
        .where((item) => item.media.type != 'movie')
        .toList();
    final now = DateTime.now();
    return List.generate(7, (index) {
      final date = scoutScheduleDate(scoutScheduleDay(start, index));
      return ScoutScheduleDay(date: date, items: [
        for (final (position, work) in shows.indexed)
          if (date == scoutScheduleDate(scoutScheduleDay(now, position)))
            ScoutScheduleItem(
              workId: work.media.key,
              libraryId: work.libraryId!,
              storageId: work.storageId,
              title: work.media.title,
              poster: work.media.poster,
              metadataSource: work.media.anilistId == null ? 'tmdb' : 'anilist',
              seasonNumber: work.seasonNumber ?? 1,
              episodeNumber: 5,
              episodeCode: 'S01E05',
              airDate: date,
              airTime: work.media.anilistId != null ? '23:30' : '',
              airingAt: work.media.anilistId != null
                  ? DateTime(now.year, now.month, now.day + position, 23, 30)
                  : null,
              upcoming: position > 0,
              obtained: position == 0,
            ),
      ]);
    });
  }

  @override
  Future<Json> retryWork(String id, String? storage) async {
    final work =
        (await library(storage)).firstWhere((item) => item.libraryId == id);
    await acquire(work.media
        .acquireParameters(season: work.seasonNumber, storageId: storage));
    return {'status': 'queued', 'message': '该作品已加入补缺队列。'};
  }

  @override
  Future<Json> cancelAcquisition(String id, String? storage) async {
    _library.removeWhere((item) => item.libraryId == id && item.storageId == storage);
    return {'status': 'untracked'};
  }

  @override
  Future<Json> cleanupWork(String id, String? storage) async {
    final work =
        (await library(storage)).firstWhere((item) => item.libraryId == id);
    _library.removeWhere((item) =>
        item.media.key == work.media.key && item.storageId == work.storageId);
    return {'status': 'cleaned'};
  }

  @override
  Future<Json> refetchWork(String id, String? storage, String message) async {
    await retryWork(id, storage);
    return {'status': 'queued', 'message': 'Agent 已收到反馈，换源任务已入队。'};
  }

  @override
  Future<ScoutActivityFeed> activity(String? storage) async {
    for (var i = 0; i < _active.length; i++) {
      final item = _active[i];
      if (!item.queued && (storage == null || item.storageId == storage)) {
        final percent = (item.percent ?? 0) + 6;
        _active[i] = item.copyWith(
            percent: percent > 95 ? 35 : percent,
            step: percent > 65 ? '正在整理并核验媒体文件…' : item.step);
      }
    }
    return ScoutActivityFeed(
        active: _active
            .where((item) => storage == null || item.storageId == storage),
        recent: _recent
            .where((item) => storage == null || item.storageId == storage));
  }

  @override
  Future<List<ScoutNotification>> notifications() async =>
      List.unmodifiable(_notifications);
  @override
  Future<List<DateTime>> notificationMeta(String? storage) async =>
      _notifications
          .map((item) => item.createdAt)
          .whereType<DateTime>()
          .toList();

  @override
  Future<void> cancel(String id) async {
    final index = _active.indexWhere((item) => item.id == id && item.queued);
    if (index == -1) throw const NetworkException('任务已无法取消。');
    _recent.insert(0, _active.removeAt(index).copyWith(status: 'cancelled'));
  }

  @override
  Future<void> retry(String id) async {
    final index = _recent.indexWhere((item) => item.id == id && item.failed);
    if (index == -1) throw const NetworkException('任务已无法重试。');
    _active.add(_recent.removeAt(index).copyWith(
        status: 'queued',
        position: _active.where((item) => item.queued).length + 1));
  }

  @override
  Future<ScoutConfig> config() async => _config;
  @override
  Future<ScoutConfig> updateConfig(Json inputs) async {
    _config = ScoutConfig.fromJson(
        {..._config.toJson(), ...ScoutApiClient.configPatch(inputs)});
    return _config;
  }

  @override
  Future<Json> patrol() async {
    _notifications.insert(
        0,
        ScoutNotification(
            id: 'patrol-${++_next}',
            title: '全量巡检已完成',
            body: '演示工作区已完成巡检。',
            createdAt: DateTime.now()));
    return {'ok': true};
  }

  @override
  Future<List<Json>> serviceHealth() async => [
    {'key': 'pansou', 'service': 'PanSou', 'configured': true, 'ok': true},
    {
      'key': 'subtitle',
      'service': '字幕 API',
      'configured': true,
      'ok': false,
      'error': 'HTTP 502',
    },
    {'key': 'agent', 'service': 'Agent API', 'configured': false, 'ok': false},
    {'key': 'omdb', 'service': 'OMDb API', 'configured': true, 'ok': true},
  ];

  @override
  Future<List<Json>> metadataHealth({bool refresh = false}) async => [
        {'service': 'TMDB', 'ok': true, 'latencyMs': 120},
        {'service': 'AniList', 'ok': true, 'latencyMs': 210}
      ];
  @override
  Future<Json> attention(String? storage) async => {
        'count': 1,
        'severity': 'warning',
        'items': [
          {'title': '媒体库存在待补齐集数'}
        ]
      };

  @override
  Future<ScoutQrSession> startQr(DriveBrand brand) async {
    final image = await rootBundle.load('assets/scout/mock-qr.png');
    return ScoutQrSession(
        brand: brand,
        image:
            image.buffer.asUint8List(image.offsetInBytes, image.lengthInBytes),
        data: {});
  }

  @override
  Future<ScoutQrSession> pollQr(ScoutQrSession session) async => session;
  @override
  Future<void> confirmQr(ScoutQrSession session) async {
    final brand = session.brand;
    final extra = ScoutStorage(
        id: 'cs_mock_${++_next}',
        brand: brand.path,
        name: '${brand.label} · 演示绑定');
    _config = _config.copyWith(storages: [..._config.storages, extra]);
  }

  @override
  void close() {}
}
