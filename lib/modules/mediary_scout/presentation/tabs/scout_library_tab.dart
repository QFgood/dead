import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/storage/prefs_store.dart';
import '../../../../core/widgets/app_widgets.dart';

import '../../../../core/widgets/shell_motion.dart';
import '../../../../core/widgets/tactile_card.dart';
import '../../data/models/scout_library_item.dart';
import '../scout_providers.dart';
import '../widgets/media_poster_card.dart';
import '../widgets/scout_feedback.dart';
import '../widgets/scout_media_detail_page.dart';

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
  String _query = '', _category = '全部', _status = '全部';

  bool _matches(ScoutLibraryItem item) {
    if (![item.media.title, item.media.originalTitle]
        .any((title) => title.toLowerCase().contains(_query))) {
      return false;
    }
    if (_category != '全部' && item.category != _category) return false;
    return switch (_status) {
      '已完结' => item.complete,
      '有缺集' => item.missingAired.isNotEmpty,
      '追更中' => !item.complete && item.missingAired.isEmpty,
      _ => true,
    };
  }

  String _mediaKey(ScoutLibraryItem item) =>
      '${item.media.tmdbId ?? ''}|${item.media.anilistId ?? ''}|${item.media.title}|${item.storageId ?? ''}';

  void _open(ScoutLibraryItem item, List<ScoutLibraryItem> all) {
    final key = _mediaKey(item);
    final seasons = all
        .where((candidate) => _mediaKey(candidate) == key)
        .toList()
      ..sort((a, b) => (a.seasonNumber ?? 0).compareTo(b.seasonNumber ?? 0));
    Navigator.of(context).push(CupertinoPageRoute<void>(
        builder: (context) => ScoutMediaDetailPage(
            instance: widget.instance, items: seasons, heroTag: key)));
  }

  @override
  Widget build(BuildContext context) {
    final instance = widget.instance;
    final view = ref.watch(_libraryViewProvider);
    final grid = view.valueOrNull ?? false;
    final library = ref.watch(scoutLibraryProvider(instance));
    final prefix = ref.watch(scoutPosterPrefixProvider(instance)).valueOrNull ??
        'https://image.tmdb.org/t/p/w342';
    final padding = shellListPadding(context);
    return CustomScrollView(cacheExtent: 400, slivers: [
      SliverPadding(
          padding: padding.copyWith(bottom: 0),
          sliver: SliverList.list(children: [
            Row(children: [
              Expanded(
                  child: Text('媒体库',
                      style: Theme.of(context).textTheme.headlineSmall)),
              IconButton(
                  tooltip: grid ? '切换列表' : '切换网格',
                  icon: Icon(grid ? Icons.view_list_outlined : Icons.grid_view),
                  onPressed: view.isLoading
                      ? null
                      : () => ref
                          .read(_libraryViewProvider.notifier)
                          .select(!grid)),
            ]),
            const SizedBox(height: 8),
            TextField(
                decoration: const InputDecoration(
                    labelText: '过滤本地媒体库', prefixIcon: Icon(Icons.search)),
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase())),
            const SizedBox(height: 8),
            Wrap(spacing: 6, children: [
              for (final label in const ['全部', '电影', '剧集', '动漫'])
                ChoiceChip(
                    label: Text(label),
                    selected: _category == label,
                    onSelected: (_) => setState(() => _category = label)),
            ]),
            Wrap(spacing: 6, children: [
              for (final label in const ['全部', '已完结', '追更中', '有缺集'])
                FilterChip(
                    label: Text(label == '全部' ? '全部状态' : label),
                    selected: _status == label,
                    onSelected: (_) => setState(() => _status = label)),
            ]),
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
                  itemCount: shown.length,
                  itemBuilder: (context, index) {
                    final item = shown[index];
                    return Padding(
                      key: ValueKey(_mediaKey(item)),
                      padding: const EdgeInsets.only(bottom: 10),
                      child: StaggeredEntrance(
                        index: index,
                        child: TactileCard(
                          onTap: () => _open(item, items),
                          child: ListTile(
                            leading: SizedBox(
                                width: 34,
                                child: Hero(
                                  tag: _mediaKey(item),
                                  child: MediaPoster(item.media.poster,
                                      instance: instance, prefix: prefix),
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
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount:
                                constraints.crossAxisExtent >= 550 ? 3 : 2,
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                            childAspectRatio: .66),
                        itemCount: shown.length,
                        itemBuilder: (context, index) {
                          final item = shown[index];
                          return StaggeredEntrance(
                            key: ValueKey(_mediaKey(item)),
                            index: index,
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
