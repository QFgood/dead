import 'package:dockdesk/core/widgets/dock_button.dart';
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/shell_motion.dart';
import '../../../../core/widgets/tactile_card.dart';
import '../../../../core/widgets/spring_segmented_control.dart';
import '../../../../core/network/network_exceptions.dart';
import '../../../../core/storage/prefs_store.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../../../features/auth/presentation/auth_controller.dart';
import '../../data/models/scout_library_item.dart';
import '../../data/models/scout_search_item.dart';
import '../scout_calendar_date.dart';
import '../scout_discover_page.dart';
import '../scout_providers.dart';
import '../widgets/media_poster_card.dart';
import '../widgets/scout_feedback.dart';
import '../widgets/scout_media_detail_page.dart';
import '../widgets/season_picker_sheet.dart';

class ScoutSearchTab extends ConsumerStatefulWidget {
  const ScoutSearchTab(
      {super.key,
      required this.instance,
      required this.settings,
      this.visible = true,
      this.onWorkCleaned});
  final ScoutInstance instance;
  final VoidCallback settings;
  final bool visible;
  final VoidCallback? onWorkCleaned;

  @override
  ConsumerState<ScoutSearchTab> createState() => _ScoutSearchTabState();
}

class _ScoutSearchTabState extends ConsumerState<ScoutSearchTab> {
  final _query = TextEditingController();
  ScoutSource _source = ScoutSource.tmdb;
  String? _type;
  List<ScoutSearchItem>? _items;
  List<String> _history = const [];
  Object? _error;
  int _request = 0;
  bool _loading = false, _submittingQuery = false;
  final _submittingKeys = <String>{};
  final _queuedKeys = <String>{};
  Timer? _statusPoll;
  String _displayedQuery = '';

  @override
  void didUpdateWidget(covariant ScoutSearchTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visible != widget.visible) _scheduleStatus();
  }

  void _scheduleStatus() {
    _statusPoll?.cancel();
    if (!widget.visible ||
        !(_items ?? []).any((item) =>
            _queuedKeys.contains(item.key) ||
            item.libraryStatus == ScoutLibraryStatus.acquiring)) {
      return;
    }
    _statusPoll =
        Timer(const Duration(seconds: 12), () => _search(silent: true));
  }

  String get _historyKey => scoutPreferenceKey(
      ref.read(authProvider)?.id ?? '', widget.instance, 'search');

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadHints);
  }

  Future<void> _loadHints() async {
    if (!mounted) return;
    final saved = await ref.read(prefsStoreProvider).readJson(_historyKey);
    if (!mounted) return;
    setState(() => _history = jsonList(saved).whereType<String>().toList());
  }

  @override
  void dispose() {
    _statusPoll?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _search({bool silent = false}) async {
    if (!silent) _statusPoll?.cancel();
    final query = silent ? _displayedQuery : _query.text.trim();
    final generation = ++_request;
    if (query.isEmpty) {
      setState(() {
        _items = null;
        _error = null;
        _loading = false;
      });
      return;
    }
    final source = _source;
    final type = source == ScoutSource.tmdb ? _type : null;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final client =
          await ref.read(scoutClientProvider(widget.instance).future);
      final response = await client.search(query, source,
          type: type, storage: ref.read(scoutStorageProvider(widget.instance)));
      if (!mounted || generation != _request) return;
      setState(() {
        _items = response;
        _displayedQuery = query;
        for (final item in response) {
          _queuedKeys.remove(item.key);
        }
        if (!silent) {
          _history = [query, ..._history.where((item) => item != query)]
              .take(8)
              .toList();
        }
      });
      if (!silent) {
        await ref.read(prefsStoreProvider).writeJson(_historyKey, _history);
      }
    } catch (error) {
      if (mounted && generation == _request && !silent) {
        setState(() => _error = error);
      }
    } finally {
      if (mounted && generation == _request) {
        if (!silent) setState(() => _loading = false);
        _scheduleStatus();
      }
    }
  }

  Future<void> _acquire({ScoutSearchItem? item, ValueChanged<String>? submitted}) async {
    final key = item?.key;
    if (key == null ? _submittingQuery : _submittingKeys.contains(key)) return;
    setState(() {
      if (key == null) {
        _submittingQuery = true;
      } else {
        _submittingKeys.add(key);
      }
    });
    try {
      final instance = widget.instance;
      final client = await ref.read(scoutClientProvider(instance).future);
      if (!mounted) return;
      final storage = ref.read(scoutStorageProvider(instance));
      if (item == null) {
        final result = await client.acquire({
          'query': _query.text.trim(),
          if (_type != null) 'type': _type,
          if (storage != null) 'storageId': storage
        });
        if (!mounted) return;
        if (result.status != 'ambiguous') {
          showMessage(
              context, result.message.isEmpty ? '获取请求已提交' : result.message);
          refreshScout(ref, instance);
          return;
        }
        item = await _choose(result.candidates);
      }
      if (item == null || !mounted) return;
      var seasons = <int?>[null];
      List<int>? aniListSeasons;
      var allAniListSeasons = false;
      if (item.canDiscoverAniListSeasons && !item.reserve) {
        final chain = await client.aniListSeasons(item.anilistId!, storage);
        if (!mounted) return;
        if (item.hasAniListSeries && chain.isEmpty) {
          throw const NetworkException('暂时无法读取 AniList 季度，请稍后重试。');
        }
        if (chain.length >= 2 || item.hasAniListSeries) {
          final selected = await SeasonPickerBottomSheet.show(
            context,
            chain.map((season) => season.seasonNumber).toList(),
            statusLabels: {
              for (final season in chain)
                if (season.tracked || season.obtained)
                  season.seasonNumber: season.obtained ? '已获取' : '已追踪',
            },
          );
          if (!mounted || selected == null) return;
          allAniListSeasons = selected.contains(null);
          aniListSeasons = selected.whereType<int>().toList();
        }
      }
      if (item.anilistId == null &&
          item.type != 'movie' &&
          item.seasonNumbers.isNotEmpty) {
        final selected =
            await SeasonPickerBottomSheet.show(context, item.seasonNumbers);
        if (!mounted || selected == null) return;
        // A missing TMDB season defaults to S1 at the Agent endpoint.
        seasons = selected.contains(null) ? item.seasonNumbers : selected;
      }
      for (final season in seasons) {
        var result = await client.acquire(item.acquireParameters(
            season: season,
            storageId: storage,
            aniListSeasons: aniListSeasons,
            allAniListSeasons: allAniListSeasons));
        if (!mounted) return;
        if (result.status == 'ambiguous') {
          final candidate = await _choose(result.candidates);
          if (candidate == null || !mounted) return;
          result = await client.acquire(
              candidate.acquireParameters(season: season, storageId: storage));
          if (!mounted) return;
        }
        if (result.status == 'requested' ||
            result.status == 'already_running' ||
            result.status == 'queued') {
          _queuedKeys.add(item.key);
        }
        submitted?.call(result.status);
        showMessage(
            context,
            result.message.isNotEmpty
                ? result.message
                : switch (result.status) {
                    'reserved' => '已预定作品',
                    'already_tracked' => '作品已在追踪中',
                    'requested' => '已加入获取队列',
                    _ => '请在活动中查看请求状态',
                  });
      }
      refreshScout(ref, instance);
    } catch (error) {
      if (mounted) showFailure(context, error);
    } finally {
      if (mounted) {
        setState(() {
          if (key == null) {
            _submittingQuery = false;
          } else {
            _submittingKeys.remove(key);
          }
        });
        _scheduleStatus();
      }
    }
  }

  Future<ScoutSearchItem?> _choose(List<ScoutSearchItem> candidates) =>
      showModalBottomSheet<ScoutSearchItem>(
          context: context,
          showDragHandle: true,
          builder: (context) => SafeArea(
                child: ListView.builder(
                  shrinkWrap: true,
                  scrollCacheExtent: const ScrollCacheExtent.pixels(800),
                  padding: const EdgeInsets.all(16),
                  itemCount: candidates.isEmpty ? 2 : candidates.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Text('选择匹配作品',
                          style: Theme.of(context).textTheme.titleLarge);
                    }
                    if (candidates.isEmpty) {
                      return const ListTile(title: Text('没有可用候选作品'));
                    }
                    final item = candidates[index - 1];
                    return ListTile(
                        title: Text(item.title),
                        subtitle: Text([
                          item.originalTitle,
                          if (item.year != null) '${item.year}'
                        ].join(' · ')),
                        onTap: () => Navigator.pop(context, item));
                  },
                ),
              ));

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final prefix =
        ref.watch(scoutPosterPrefixProvider(widget.instance)).valueOrNull ??
            'https://image.tmdb.org/t/p/w342';
    final padding = shellListPadding(context);
    final items = !_loading && _error == null ? _items : null;
    return CustomScrollView(scrollCacheExtent: const ScrollCacheExtent.pixels(800), slivers: [
      SliverPadding(
          padding: padding.copyWith(bottom: 0),
          sliver: SliverList.list(children: [
            Text('搜索与获取', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            TextField(
                controller: _query,
                textInputAction: TextInputAction.search,
                maxLength: 256,
                decoration: InputDecoration(
                    labelText: '搜索影视或动漫',
                    counterText: '',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: DockIconButton(
                        tooltip: '提交搜索',
                        onPressed: _search,
                        icon: const Icon(Icons.arrow_forward))),
                onSubmitted: (_) => _search()),
            const SizedBox(height: 12),
            SpringSegmentedControl<ScoutSource>(
                options: const {
                  ScoutSource.tmdb: 'TMDB',
                  ScoutSource.anilist: 'AniList'
                },
                value: _source,
                onChanged: (value) {
                  setState(() => _source = value);
                  _search();
                }),
            if (_source == ScoutSource.tmdb) ...[
              const SizedBox(height: 8),
              SpringSegmentedControl<String?>(
                  options: const {null: '全部', 'movie': '电影', 'tv': '剧集'},
                  value: _type,
                  onChanged: (type) {
                    setState(() => _type = type);
                    _search();
                  }),
            ],
            const SizedBox(height: 12),
            if (_loading)
              const ScoutFeedback()
            else if (_error != null)
              ScoutFeedback(
                  error: _error,
                  instance: widget.instance,
                  retry: _search,
                  settings: widget.settings)
            else if (_items == null) ...[
              TactileCard(
                onTap: () {
                  FocusScope.of(context).unfocus();
                  Navigator.of(context).push(CupertinoPageRoute<void>(
                    builder: (_) => ScoutDiscoverPage(
                      instance: widget.instance,
                      acquire: (item, done) => _acquire(item: item, submitted: done),
                    ),
                  ));
                },
                child: ListTile(
                  dense: true,
                  leading: Icon(Icons.auto_awesome, color: colors.primary),
                  title: const Text('影视推荐 · 卡片发现'),
                  subtitle: const Text('左右滑动刷近期高分影视与待播新番'),
                  trailing: const Icon(Icons.chevron_right),
                ),
              ),
              if (_history.isNotEmpty) ...[
                const SectionTitle('最近搜索'),
                Wrap(spacing: 8, children: [
                  for (final query in _history)
                    DockChip(
                        label: Text(query),
                        onPressed: () {
                          _query.text = query;
                          _search();
                        })
                ]),
              ],
              if (widget.visible) ...[
                _ServiceHealthCard(instance: widget.instance, metadata: true),
                _ServiceHealthCard(instance: widget.instance),
              ],
            ] else ...[
              if (_source == ScoutSource.tmdb)
                Align(
                    alignment: Alignment.centerLeft,
                    child: DockTextButton(
                        onPressed:
                            _submittingQuery || _query.text.trim().isEmpty
                                ? null
                                : () => _acquire(),
                        child: const Text('按关键词获取'))),
              if (_items!.isEmpty)
                const TactileCard(child: ListTile(title: Text('未找到匹配作品'))),
            ],
          ])),
      if (items != null)
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: padding.left),
          sliver: SliverList.builder(
            addRepaintBoundaries: false,
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final tag = ('search', item.key, index);
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: RepaintBoundary(
                  key: ValueKey(item.key),
                  child: TactileCard(
                      onTap: () => _openWork(item, tag),
                      child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                  width: 74,
                                  child: Hero(
                                    tag: tag,
                                    child: MediaPoster(item.poster,
                                        instance: widget.instance,
                                        prefix: prefix),
                                  )),
                              const SizedBox(width: 12),
                              Expanded(
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                    if (item.lastSavedAt case final date?)
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                              color: colors.bgSurfaceElevated,
                                              borderRadius:
                                                  BorderRadius.circular(12)),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 8, vertical: 4),
                                            child: Text(
                                                '上次保存 ${scoutCalendarDate(date)}',
                                                style: TextStyle(
                                                    fontSize: 11,
                                                    color:
                                                        colors.textSecondary)),
                                          ),
                                        ),
                                      ),
                                    Text(item.title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium),
                                    Text(
                                        [
                                          if (item.originalTitle.isNotEmpty)
                                            item.originalTitle,
                                          if (item.year != null) '${item.year}',
                                          if (item.hasAniListSeries)
                                            '${item.seasonCount} 季'
                                          else if (item.episodeCount != null)
                                            '${item.episodeCount} 集'
                                        ].join(' · '),
                                        style: TextStyle(
                                            color: colors.textSecondary)),
                                    if (item.overview.isNotEmpty)
                                      Text(item.overview,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis),
                                    const SizedBox(height: 6),
                                    _acquireButton(item, tag),
                                  ])),
                            ],
                          ))),
                ),
              );
            },
          ),
        ),
      SliverToBoxAdapter(child: SizedBox(height: padding.bottom)),
    ]);
  }

  Widget _acquireButton(ScoutSearchItem item, Object tag) {
    final series = item.hasAniListSeries;
    final busy = _submittingKeys.contains(item.key) ||
        (!series &&
            (_queuedKeys.contains(item.key) ||
                item.libraryStatus == ScoutLibraryStatus.acquiring));
    final acquired = item.libraryStatus == ScoutLibraryStatus.acquired;
    final missing = item.libraryStatus == ScoutLibraryStatus.missing;
    final seasons = item.type != 'movie' && item.seasonNumbers.isNotEmpty;
    final background =
        acquired ? const Color(0xFF26262A) : const Color(0xFF15803D);
    final foreground = acquired ? const Color(0xFFD1D5DB) : Colors.white;
    return DockPrimaryButton(glass: false,
      key: ValueKey('acquire:${item.key}'),
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        disabledBackgroundColor: background,
        disabledForegroundColor: foreground,
      ),
      onPressed: busy
          ? null
          : !series && (acquired || missing)
              ? () => _openWork(item, tag)
              : () => _acquire(item: item),
      icon: busy
          ? SizedBox.square(
              dimension: 14,
              child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: foreground,
                  value: MediaQuery.disableAnimationsOf(context) ? .65 : null))
          : Icon(acquired ? Icons.check : Icons.download_rounded, size: 16),
      child: Text(busy
          ? '正在获取...'
          : acquired
              ? '已获取'
              : series
                  ? '选季获取'
                  : missing
                      ? '查看缺集 / 重试'
                      : item.reserve
                          ? '预定'
                          : seasons
                              ? '选季获取'
                              : '获取'),
    );
  }

  Future<void> _openWork(ScoutSearchItem item, Object tag) async {
    if (item.libraryStatus != ScoutLibraryStatus.acquired &&
        item.libraryStatus != ScoutLibraryStatus.missing) {
      await Navigator.of(context).push(CupertinoPageRoute<void>(
          builder: (_) => ScoutMediaDetailPage(
              instance: widget.instance,
              items: [ScoutLibraryItem(media: item)],
              heroTag: tag,
              preview: true)));
      return;
    }
    try {
      final library =
          await ref.read(scoutLibraryProvider(widget.instance).future);
      if (!mounted) return;
      final first = library.where((entry) => entry.matches(item)).firstOrNull;
      final matched = first == null
          ? <ScoutLibraryItem>[]
          : library
              .where((entry) =>
                  entry.media.key == first.media.key &&
                  entry.storageId == first.storageId)
              .toList();
      if (matched.isEmpty) {
        showMessage(context, '媒体库状态已变化，请查看刷新后的搜索结果。');
        await _search(silent: true);
        return;
      }
      await Navigator.of(context).push(CupertinoPageRoute<void>(
        builder: (_) => ScoutMediaDetailPage(
            instance: widget.instance,
            items: matched,
            heroTag: tag,
            onCleaned: widget.onWorkCleaned),
      ));
      if (mounted) await _search(silent: true);
    } catch (error) {
      if (mounted) showFailure(context, error);
    }
  }
}

final _metadataRetry = StateProvider.autoDispose.family<int, ScoutInstance>(
    (ref, instance) => 0);

final _metadataHealth = FutureProvider.autoDispose
    .family<List<Json>, ScoutInstance>((ref, instance) async {
      final retry = ref.watch(_metadataRetry(instance));
      final client = await ref.watch(scoutClientProvider(instance).future);
      final services = await client.metadataHealth(refresh: retry > 0);
      if (services.isEmpty) throw const NetworkException('元数据检测未返回结果');
      return services;
    });

final _serviceHealth = FutureProvider.autoDispose
    .family<List<Json>, ScoutInstance>((ref, instance) async {
      final client = await ref.watch(scoutClientProvider(instance).future);
      return client.serviceHealth();
    });

class _ServiceHealthCard extends ConsumerWidget {
  const _ServiceHealthCard({required this.instance, this.metadata = false});
  final bool metadata;
  final ScoutInstance instance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = metadata ? _metadataHealth(instance) : _serviceHealth(instance);
    final result = ref.watch(provider);
    if (result.asData?.value.isEmpty == true && !result.isLoading) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(metadata ? '元数据连接' : 'API 连接'),
        TactileCard(
          onTap: result.isLoading ? null : () {
            if (metadata) {
              ref.read(_metadataRetry(instance).notifier).state++;
            } else {
              ref.invalidate(provider);
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: result.when(
              skipLoadingOnRefresh: false,
              skipLoadingOnReload: false,
              loading: () => const Text('检测中...'),
              error: (_, _) => const Text('检测失败，点击重试'),
              data: (services) => Wrap(
                spacing: 14,
                runSpacing: 7,
                children: [
                  for (final service in services) _indicator(context, service),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _indicator(BuildContext context, Json service) {
    final colors = AppColors.of(context);
    final configured = metadata || service['configured'] == true;
    final ok = service['ok'] == true;
    final name = jsonString(service['service']);
    final failed = configured && !ok;
    final latency = service['latencyMs'];
    var label = configured ? name : '$name (未配置)';
    if (metadata && failed) {
      label = '$name ${service['error'] == '连接超时' ? '超时' : '异常'}';
    } else if (metadata && latency is num) {
      label = '$name $latency ms';
    }
    final status = !configured
        ? '未配置'
        : ok
        ? '正常'
        : '异常';
    return Semantics(
      label: '$label，$status',
      excludeSemantics: true,
      button: failed,
      onTap: failed ? () => _showError(context, service) : null,
      child: DockTapSurface(
        onTap: failed ? () => _showError(context, service) : null,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.circle,
              key: ValueKey('service-${service['key'] ?? name}'),
              size: 10,
              color: !configured
                  ? colors.textSecondary
                  : ok
                  ? colors.statusRunning
                  : colors.statusError,
            ),
            const SizedBox(width: 5),
            Flexible(child: Text(label)),
          ],
        ),
      ),
    );
  }

  void _showError(BuildContext context, Json service) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(jsonString(service['error'], '连接失败'))),
    );
  }
}
