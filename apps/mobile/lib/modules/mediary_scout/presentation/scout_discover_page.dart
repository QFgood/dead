import 'package:dockdesk/core/widgets/dock_button.dart';
import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageRoute;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/icons/icons.dart' as icons;
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../../core/network/network_exceptions.dart';
import '../data/models/scout_library_item.dart';
import '../data/models/scout_search_item.dart';
import 'scout_providers.dart';
import 'widgets/media_poster_card.dart';
import 'widgets/scout_media_detail_page.dart';

const _categories = ['movie', 'tv', 'anime'];
const _titles = ['TMDB · 近期高分电影', 'TMDB · 近期高分剧集', 'AniList · 即将上映新番'];
const _tabs = [
  prism.NavigationDockDestination(
    label: '电影',
    glyph: icons.Glyph([
      icons.GlyphBox(2, 4, 22, 20, 3),
      icons.GlyphPath(
        'M3 10H21M6 4L9 10M13 4L16 10',
        role: icons.GlyphRole.line,
      ),
    ]),
  ),
  prism.NavigationDockDestination(
    label: '剧集',
    glyph: icons.Glyph([
      icons.GlyphBox(2, 4, 22, 17, 3),
      icons.GlyphPath('M8 21H16M12 17V21', role: icons.GlyphRole.line),
    ]),
  ),
  prism.NavigationDockDestination(
    label: '动漫',
    glyph: icons.Glyph([
      icons.GlyphPath('M12 2L15 9L22 10L17 15L18 22L12 18L6 22L7 15L2 10L9 9Z'),
    ]),
  ),
];

class ScoutDiscoverPage extends ConsumerStatefulWidget {
  const ScoutDiscoverPage({
    super.key,
    required this.instance,
    required this.acquire,
  });
  final ScoutInstance instance;
  final Future<void> Function(ScoutSearchItem, ValueChanged<String>) acquire;
  @override
  ConsumerState<ScoutDiscoverPage> createState() => _DiscoverState();
}

class _Feed {
  final queue = <_Pick>[];
  final seen = <String>{};
  int page = 1;
  bool loading = false, more = true, failed = false;
}

class _Pick {
  _Pick(Json row) : media = ScoutSearchItem.fromJson(row) {
    final tmdb = row['tmdbScore'],
        anime = row['anilistScore'],
        tomato = row['rottenTomatoes'];
    final score = tmdb is num && tmdb > 0 ? tmdb.toStringAsFixed(1) : null;
    rating = anime is num && anime > 0
        ? '★ AniList $anime%'
        : tomato is String
        ? '🍅 $tomato${score == null ? '' : ' · ⭐ $score'}'
        : score == null
        ? (media.anilistId == null ? '暂无评分' : '')
        : '⭐ TMDB $score';
    final season = const {
      'SPRING': '春',
      'SUMMER': '夏',
      'FALL': '秋',
      'WINTER': '冬',
    }[row['broadcastSeason'] ?? row['season']];
    date = jsonString(row['releaseDate']);
    if (date.isEmpty) {
      date = [
        if (media.year != null) '${media.year}',
        if (season != null) season,
      ].join(' ');
    }
    tags = [
      ...jsonList(row['genres']).whereType<String>().take(3),
      if (row['runtime'] is num) "${row['runtime']} 分钟",
      if (media.seasonCount != null) '${media.seasonCount} 季',
      if (media.episodeCount != null) '${media.episodeCount} 集',
    ].join('  ·  ');
  }
  final ScoutSearchItem media;
  late final String rating, tags;
  late String date;
  String? status;
}

class _DiscoverState extends ConsumerState<ScoutDiscoverPage>
    with SingleTickerProviderStateMixin {
  final _feeds = List.generate(3, (_) => _Feed());
  int _tab = 0;
  late final AnimationController _x;
  _Feed get _feed => _feeds[_tab];

  @override
  void initState() {
    super.initState();
    _x = AnimationController.unbounded(vsync: this);
    unawaited(_load(0));
  }

  @override
  void dispose() {
    _x.dispose();
    super.dispose();
  }

  Future<void> _load(int tab) async {
    final feed = _feeds[tab];
    if (feed.loading || !feed.more || feed.queue.length > 3) return;
    feed.loading = true;
    feed.failed = false;
    try {
      final storage = ref.read(scoutStorageProvider(widget.instance));
      final client = await ref.read(
        scoutClientProvider(widget.instance).future,
      );
      // Skip filtered pages but cap automatic requests when a library is large.
      for (var attempt = 0; mounted && feed.more && attempt < 4; attempt++) {
        final batch = await client.discover(
          _categories[tab],
          feed.page,
          storage,
        );
        if (!mounted) return;
        feed.more = batch.hasMore;
        feed.page++;
        for (final row in batch.items) {
          final pick = _Pick(row);
          if (row['inLibrary'] != true && feed.seen.add(pick.media.key)) {
            feed.queue.add(pick);
          }
        }
        if (feed.queue.length > 3) break;
      }
    } catch (_) {
      feed.failed = true;
    } finally {
      feed.loading = false;
      if (mounted && tab == _tab) setState(() {});
    }
  }

  Future<void> _release(double velocity) async {
    final feed = _feed;
    final fling = velocity.abs() > 650;
    final dismiss = fling || _x.value.abs() > .26;
    final direction = fling ? velocity.sign : _x.value.sign;
    try {
      await _x
          .animateTo(
            dismiss ? direction * 1.45 : 0,
            duration: Duration(
              milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 210,
            ),
            curve: Curves.easeOutCubic,
          )
          .orCancel;
    } on TickerCanceled {
      return;
    }
    if (!mounted || !dismiss || feed != _feed) return;
    HapticFeedback.selectionClick();
    _x.value = 0;
    setState(() => feed.queue.removeAt(0));
    unawaited(_load(_tab));
  }

  Future<void> _submit(_Pick pick) async {
    if (pick.status != null) return;
    setState(() => pick.status = '获取中...');
    String? label;
    try {
      await widget.acquire(pick.media, (status) {
        label = switch (status) {
          'requested' || 'queued' || 'already_running' => '已加入队列',
          'reserved' => '已预定',
          'already_tracked' => '已追踪',
          _ => null,
        };
      });
    } finally {
      if (mounted) setState(() => pick.status = label);
    }
  }

  void _details(_Pick pick) {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (detailContext) => ScoutMediaDetailPage(
          instance: widget.instance,
          items: [
            ScoutLibraryItem(
              media: pick.media,
              releaseStatus: pick.media.reserve
                  ? ScoutReleaseStatus.upcoming
                  : ScoutReleaseStatus.unknown,
            ),
          ],
          heroTag: pick,
          preview: true,
          previewAction: DockPrimaryButton(
            onPressed: pick.status != null
                ? null
                : () {
                    Navigator.of(detailContext).pop();
                    _submit(pick);
                  },
            child: Text(
              pick.status ??
                  (pick.media.reserve
                      ? '预定'
                      : pick.media.type == 'movie'
                      ? '一键获取'
                      : '选季获取'),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final feed = _feed;
    return Scaffold(
        bottomNavigationBar: prism.NavigationDock(
          destinations: _tabs,
          selectedIndex: _tab,
          onSelected: (i) {
            if (i == _tab) return;
            _x.value = 0;
            setState(() => _tab = i);
            unawaited(_load(i));
          },
        ),
        body: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
            child: Column(
              children: [
                Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 9,
                        ),
                        child: Text(
                          _titles[_tab],
                          style: TextStyle(
                            color: colors.onPrimaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    DockIconButton(filled: true,
                      tooltip: '退出推荐',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: feed.queue.isEmpty
                      ? Center(
                          child: feed.loading
                              ? const CircularProgressIndicator()
                              : !feed.more
                              ? const Text('本分类暂时没有更多推荐')
                              : DockTextButton(
                                  onPressed: () {
                                    unawaited(_load(_tab));
                                    setState(() {});
                                  },
                                  child: Text(
                                    feed.failed ? '推荐加载失败，点击重试' : '继续查找未入库作品',
                                  ),
                                ),
                        )
                      : LayoutBuilder(
                          builder: (context, box) {
                            return GestureDetector(
                              key: const ValueKey('discover-deck'),
                              onHorizontalDragUpdate: (e) {
                                if (!_x.isAnimating) {
                                  _x.value += e.delta.dx / box.maxWidth;
                                }
                              },
                              onHorizontalDragEnd: (e) {
                                if (!_x.isAnimating) {
                                  _release(e.velocity.pixelsPerSecond.dx);
                                }
                              },
                              onHorizontalDragCancel: () {
                                if (!_x.isAnimating) {
                                  _x.animateTo(
                                    0,
                                    duration: const Duration(milliseconds: 150),
                                  );
                                }
                              },
                              child: Stack(
                                fit: StackFit.expand,
                                clipBehavior: Clip.none,
                                children: [
                                  for (
                                    var i = feed.queue.length.clamp(1, 3) - 1;
                                    i >= 0;
                                    i--
                                  )
                                    AnimatedBuilder(
                                      key: ObjectKey(feed.queue[i]),
                                      animation: _x,
                                      child: RepaintBoundary(
                                        child: IgnorePointer(
                                          ignoring: i != 0,
                                          child: ExcludeSemantics(
                                            excluding: i != 0,
                                            child: HeroMode(
                                              enabled: i == 0,
                                              child: _card(
                                                feed.queue[i],
                                                active: i == 0,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      builder: (context, child) {
                                        if (i == 0) {
                                          return Transform.translate(
                                            offset: Offset(
                                              _x.value * box.maxWidth,
                                              0,
                                            ),
                                            child: Transform.rotate(
                                              angle: _x.value * .105,
                                              child: child,
                                            ),
                                          );
                                        }
                                        final depth =
                                            i - _x.value.abs().clamp(0.0, 1.0);
                                        return Transform.translate(
                                          offset: Offset(0, depth * 8),
                                          child: Transform.scale(
                                            scale: 1 - depth * .045,
                                            alignment: Alignment.bottomCenter,
                                            child: child,
                                          ),
                                        );
                                      },
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      );
  }

  Widget _card(_Pick pick, {required bool active}) {
    final media = pick.media;
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.hardEdge,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final compact = bounds.maxHeight < 440;
          return Column(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => _details(pick),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Hero(
                        tag: pick,
                        child: MediaPoster(
                          media.poster,
                          instance: widget.instance,
                          cacheWidth: 720,
                        ),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Colors.black87],
                            stops: [.43, 1],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: pick.rating.isEmpty ? null : _chip(pick.rating),
                                  ),
                                ),
                                if (pick.date.isNotEmpty) _chip(pick.date),
                              ],
                            ),
                            const Spacer(),
                            Text(
                              media.title,
                              maxLines: compact ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (!compact &&
                                media.originalTitle.isNotEmpty &&
                                media.originalTitle != media.title)
                              Text(
                                media.originalTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white70),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (pick.tags.isNotEmpty)
                      Text(
                        pick.tags,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (media.overview.isNotEmpty) ...[
                      const SizedBox(height: 7),
                      Text(
                        media.overview,
                        maxLines: compact ? 1 : 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                    const SizedBox(height: 12),
                    DockPrimaryButton(glass: active,
                      onPressed: active && pick.status == null
                          ? () => _submit(pick)
                          : null,
                      child: Text(
                        pick.status ?? (media.reserve ? '预定' : '一键获取'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _chip(String text) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .68),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}
