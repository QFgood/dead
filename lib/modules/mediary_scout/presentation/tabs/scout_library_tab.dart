import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/storage/prefs_store.dart';
import '../../../../core/widgets/app_widgets.dart';

import '../../../../core/widgets/shell_motion.dart';
import '../../../../core/widgets/tactile_card.dart';
import '../../../../core/widgets/spring_segmented_control.dart';
import '../../data/models/scout_library_item.dart';
import '../../data/models/scout_schedule.dart';
import '../scout_providers.dart';
import '../widgets/media_poster_card.dart';
import '../widgets/scout_feedback.dart';
import '../widgets/scout_media_detail_page.dart';
import '../widgets/scout_weekly_schedule.dart';

final _libraryViewProvider =
    AsyncNotifierProvider<_LibraryViewController, bool>(
        _LibraryViewController.new);

class _LibraryViewController extends AsyncNotifier<bool> {
  static const _key = 'scout:library-view';

  @override
  Future<bool> build() async =>
      await ref.watch(prefsStoreProvider).read(_key) == 'grid';

  Future<void> select(bool grid) async {
    state = AsyncData(grid);
    await ref.read(prefsStoreProvider).write(_key, grid ? 'grid' : 'list');
  }
}

class ScoutLibraryTab extends ConsumerStatefulWidget {
  const ScoutLibraryTab(
      {super.key, required this.instance, required this.settings});
  final ScoutInstance instance;
  final VoidCallback settings;

  @override
  ConsumerState<ScoutLibraryTab> createState() => _ScoutLibraryTabState();
}

class _ScoutLibraryTabState extends ConsumerState<ScoutLibraryTab> {
  static const _sectionPreference = 'scout:library-section';
  String _query = '', _category = '全部', _status = '全部';
  bool _showSchedule = false, _openedSchedule = false;

  @override
  void initState() {
    super.initState();
    _restoreSection();
  }

  Future<void> _restoreSection() async {
    final saved = await ref.read(prefsStoreProvider).read(_sectionPreference);
    if (!mounted || _openedSchedule || saved != 'schedule') return;
    setState(() => _showSchedule = _openedSchedule = true);
  }

  Future<void> _switchSection() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _showSchedule = !_showSchedule;
      _openedSchedule = true;
    });
    await ref
        .read(prefsStoreProvider)
        .write(_sectionPreference, _showSchedule ? 'schedule' : 'library');
  }

  bool _matches(ScoutLibraryItem item) {
    if (![item.media.title, item.media.originalTitle]
        .any((title) => title.toLowerCase().contains(_query))) {
      return false;
    }
    if (_category != '全部' && item.category != _category) return false;
    return switch (_status) {
      '已完结' => item.complete,
      '有缺集' => item.missingAired.isNotEmpty,
      '追更中' => !item.upcoming &&
          item.status != 'reserved' &&
          !item.complete &&
          item.missingAired.isEmpty,
      '已预约' => item.upcoming || item.status == 'reserved',
      _ => true,
    };
  }

  String _mediaKey(ScoutLibraryItem item) =>
      '${item.media.tmdbId ?? ''}|${item.media.anilistId ?? ''}|${item.media.title}|${item.storageId ?? ''}';

  void _open(ScoutLibraryItem item, List<ScoutLibraryItem> all,
      {Object? heroTag}) {
    final key = _mediaKey(item);
    final seasons = all
        .where((candidate) => _mediaKey(candidate) == key)
        .toList()
      ..sort((a, b) => (a.seasonNumber ?? 0).compareTo(b.seasonNumber ?? 0));
    Navigator.of(context).push(CupertinoPageRoute<void>(
        builder: (context) => ScoutMediaDetailPage(
            instance: widget.instance,
            items: seasons,
            heroTag: heroTag ?? key)));
  }

  Future<void> _openScheduledWork(ScoutScheduleItem episode, Object tag) async {
    try {
      final items =
          await ref.read(scoutLibraryProvider(widget.instance).future);
      if (!mounted) return;
      final item = items
          .where((work) =>
              work.libraryId == episode.libraryId &&
              work.storageId == episode.storageId)
          .firstOrNull;
      if (item == null) {
        showMessage(context, '该作品已不在当前媒体库。');
        return;
      }
      _open(item, items, heroTag: tag);
    } catch (error) {
      if (mounted) showFailure(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final instance = widget.instance;
    final view = ref.watch(_libraryViewProvider);
    final grid = view.valueOrNull ?? false;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: Row(children: [
          Expanded(
              child: SpringSegmentedControl<bool>(
                  key: const ValueKey('scout-library-section'),
                  value: _showSchedule,
                  options: const {false: '媒体库', true: '追剧表'},
                  onChanged: (_) => _switchSection())),
          if (!_showSchedule)
            IconButton(
              tooltip: grid ? '切换列表' : '切换网格',
              icon: Icon(grid ? Icons.view_list_outlined : Icons.grid_view),
              onPressed: view.isLoading
                  ? null
                  : () => ref.read(_libraryViewProvider.notifier).select(!grid),
            ),
        ]),
      ),
      Expanded(
          child: IndexedStack(index: _showSchedule ? 1 : 0, children: [
        TickerMode(enabled: !_showSchedule, child: _library(grid)),
        if (_openedSchedule)
          TickerMode(
              enabled: _showSchedule,
              child: ScoutWeeklySchedule(
                instance: instance,
                settings: widget.settings,
                openWork: _openScheduledWork,
              )),
      ])),
    ]);
  }

  Widget _library(bool grid) {
    final instance = widget.instance;
    final library = ref.watch(scoutLibraryProvider(instance));
    final prefix = ref.watch(scoutPosterPrefixProvider(instance)).valueOrNull ??
        'https://image.tmdb.org/t/p/w342';
    final padding = shellListPadding(context, top: 8);
    return CustomScrollView(scrollCacheExtent: const ScrollCacheExtent.pixels(800), slivers: [
      SliverPadding(
          padding: padding.copyWith(bottom: 0),
          sliver: SliverList.list(children: [
            TextField(
                decoration: const InputDecoration(
                    labelText: '过滤本地媒体库', prefixIcon: Icon(Icons.search)),
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase())),
            const SizedBox(height: 8),
            SpringSegmentedControl<String>(
                value: _category,
                options: const {'全部': '全部', '电影': '电影', '剧集': '剧集', '动漫': '动漫'},
                onChanged: (label) => setState(() => _category = label)),
            const SizedBox(height: 8),
            SpringSegmentedControl<String>(
                value: _status,
                options: const {
                  '全部': '全部',
                  '已完结': '已完结',
                  '追更中': '追更中',
                  '有缺集': '有缺集',
                  '已预约': '已预约',
                },
                onChanged: (label) => setState(() => _status = label)),
            const SizedBox(height: 12),
          ])),
      SliverPadding(
          padding: padding.copyWith(top: 0),
          sliver: library.when(
            loading: () => const SliverToBoxAdapter(child: ScoutFeedback()),
            error: (error, _) => SliverToBoxAdapter(
                child: ScoutFeedback(
                    error: error,
                    instance: widget.instance,
                    settings: widget.settings,
                    retry: () =>
                        ref.invalidate(scoutLibraryProvider(instance)))),
            data: (items) {
              final groups = <String, ScoutLibraryItem>{};
              for (final item in items.where(_matches)) {
                final key = _mediaKey(item);
                final old = groups[key];
                if (old == null ||
                    item.missingAired.length > old.missingAired.length) {
                  groups[key] = item;
                }
              }
              final shown = groups.values.toList();
              if (shown.isEmpty) {
                return const SliverToBoxAdapter(
                    child:
                        TactileCard(child: ListTile(title: Text('没有匹配的作品'))));
              }
              if (!grid) {
                return SliverList.builder(
                  addRepaintBoundaries: false,
                  itemCount: shown.length,
                  itemBuilder: (context, index) {
                    final item = shown[index];
                    return Padding(
                      key: ValueKey(_mediaKey(item)),
                      padding: const EdgeInsets.only(bottom: 10),
                      child: RepaintBoundary(
                        child: TactileCard(
                          onTap: () => _open(item, items),
                          child: ListTile(
                            leading: SizedBox(
                                width: 34,
                                child: Hero(
                                  tag: _mediaKey(item),
                                  child: MediaPoster(item.media.poster,
                                      cacheWidth: 120,
                                      instance: instance,
                                      prefix: prefix),
                                )),
                            title: Text(item.media.title,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                                '${item.statusLabel} · ${item.obtainedCount}/${item.totalEpisodes}'),
                            trailing: const ListEndBadge.chevron(),
                          ),
                        ),
                      ),
                    );
                  },
                );
              }
              return SliverLayoutBuilder(
                  builder: (context, constraints) => SliverGrid.builder(
                        addRepaintBoundaries: false,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount:
                                constraints.crossAxisExtent >= 550 ? 3 : 2,
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                            childAspectRatio: .66),
                        itemCount: shown.length,
                        itemBuilder: (context, index) {
                          final item = shown[index];
                          return RepaintBoundary(
                            key: ValueKey(_mediaKey(item)),
                            child: MediaPosterCard(
                              heroTag: _mediaKey(item),
                              item: item,
                              instance: instance,
                              prefix: prefix,
                              onTap: () => _open(item, items),
                            ),
                          );
                        },
                      ));
            },
          )),
    ]);
  }
}
