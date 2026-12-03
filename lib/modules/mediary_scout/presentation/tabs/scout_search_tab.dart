import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/shell_motion.dart';
import '../../../../core/widgets/tactile_card.dart';
import '../../../../core/network/network_exceptions.dart';
import '../../../../core/storage/prefs_store.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../../../features/auth/presentation/auth_controller.dart';
import '../../data/models/scout_search_item.dart';
import '../scout_providers.dart';
import '../widgets/media_poster_card.dart';
import '../widgets/scout_feedback.dart';
import '../widgets/season_picker_sheet.dart';

class ScoutSearchTab extends ConsumerStatefulWidget {
  const ScoutSearchTab(
      {super.key, required this.instance, required this.settings});
  final ScoutInstance instance;
  final VoidCallback settings;

  @override
  ConsumerState<ScoutSearchTab> createState() => _ScoutSearchTabState();
}

class _ScoutSearchTabState extends ConsumerState<ScoutSearchTab> {
  final _query = TextEditingController();
  ScoutSource _source = ScoutSource.tmdb;
  String? _type;
  List<ScoutSearchItem>? _items;
  List<String> _history = const [];
  List<Json> _health = const [];
  Object? _error;
  int _request = 0;
  bool _loading = false, _acquiring = false;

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
    try {
      final client =
          await ref.read(scoutClientProvider(widget.instance).future);
      final health = await client.metadataHealth();
      if (mounted) setState(() => _health = health);
    } catch (_) {
      if (mounted) setState(() => _health = []);
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _query.text.trim();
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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client =
          await ref.read(scoutClientProvider(widget.instance).future);
      final response = await client.search(query, source, type: type);
      if (!mounted || generation != _request) return;
      setState(() {
        _items = response;
        _history = [query, ..._history.where((item) => item != query)]
            .take(8)
            .toList();
      });
      await ref.read(prefsStoreProvider).writeJson(_historyKey, _history);
    } catch (error) {
      if (mounted && generation == _request) setState(() => _error = error);
    } finally {
      if (mounted && generation == _request) setState(() => _loading = false);
    }
  }

  Future<void> _acquire({ScoutSearchItem? item}) async {
    if (_acquiring) return;
    setState(() => _acquiring = true);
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
      if (item.anilistId == null &&
          item.type != 'movie' &&
          item.seasonNumbers.isNotEmpty) {
        final selected =
            await SeasonPickerBottomSheet.show(context, item.seasonNumbers);
        if (!mounted || selected == null) return;
        seasons = selected;
      }
      for (final season in seasons) {
        var result = await client.acquire(
            item.acquireParameters(season: season, storageId: storage));
        if (!mounted) return;
        if (result.status == 'ambiguous') {
          final candidate = await _choose(result.candidates);
          if (candidate == null || !mounted) return;
          result = await client.acquire(
              candidate.acquireParameters(season: season, storageId: storage));
          if (!mounted) return;
        }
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
      if (mounted) setState(() => _acquiring = false);
    }
  }

  Future<ScoutSearchItem?> _choose(List<ScoutSearchItem> candidates) =>
      showModalBottomSheet<ScoutSearchItem>(
          context: context,
          showDragHandle: true,
          builder: (context) => SafeArea(
                  child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(16),
                      children: [
                    Text('选择匹配作品',
                        style: Theme.of(context).textTheme.titleLarge),
                    if (candidates.isEmpty)
                      const ListTile(title: Text('没有可用候选作品')),
                    for (final item in candidates)
                      ListTile(
                          title: Text(item.title),
                          subtitle: Text([
                            item.originalTitle,
                            if (item.year != null) '${item.year}'
                          ].join(' · ')),
                          onTap: () => Navigator.pop(context, item)),
                  ])));

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final prefix =
        ref.watch(scoutPosterPrefixProvider(widget.instance)).valueOrNull ??
            'https://image.tmdb.org/t/p/w342';
    return ListView(padding: shellListPadding(context), children: [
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
              suffixIcon: IconButton(
                  tooltip: '提交搜索',
                  onPressed: _search,
                  icon: const Icon(Icons.arrow_forward))),
          onSubmitted: (_) => _search()),
      const SizedBox(height: 12),
      Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<ScoutSource>(
            segments: const [
              ButtonSegment(value: ScoutSource.tmdb, label: Text('TMDB')),
              ButtonSegment(value: ScoutSource.anilist, label: Text('AniList'))
            ],
            selected: {_source},
            onSelectionChanged: (values) {
              setState(() => _source = values.single);
              _search();
            },
          )),
      if (_source == ScoutSource.tmdb)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(spacing: 8, children: [
              for (final (label, type) in const [
                ('全部', null),
                ('电影', 'movie'),
                ('剧集', 'tv')
              ])
                ChoiceChip(
                    label: Text(label),
                    selected: _type == type,
                    onSelected: (_) {
                      setState(() => _type = type);
                      _search();
                    }),
            ])),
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
        if (_history.isNotEmpty) ...[
          const SectionTitle('最近搜索'),
          Wrap(spacing: 8, children: [
            for (final query in _history)
              ActionChip(
                  label: Text(query),
                  onPressed: () {
                    _query.text = query;
                    _search();
                  })
          ]),
        ],
        const SectionTitle('元数据连接'),
        TactileCard(
            child: Padding(
                padding: const EdgeInsets.all(14),
                child: Wrap(
                    spacing: 14,
                    runSpacing: 7,
                    children: _health.isEmpty
                        ? [const Text('暂无连通状态')]
                        : [
                            for (final service in _health)
                              Text(
                                  '● ${jsonString(service['service'])} ${service['latencyMs'] ?? '—'} ms',
                                  style: TextStyle(
                                      color: service['ok'] == true
                                          ? colors.statusRunning
                                          : colors.statusError)),
                          ]))),
      ] else ...[
        if (_source == ScoutSource.tmdb)
          Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                  onPressed: _acquiring || _query.text.trim().isEmpty
                      ? null
                      : () => _acquire(),
                  child: const Text('按关键词获取'))),
        if (_items!.isEmpty)
          const TactileCard(child: ListTile(title: Text('未找到匹配作品'))),
        for (final (index, item) in _items!.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: StaggeredEntrance(
              key: ValueKey((item.tmdbId, item.anilistId, item.title)),
              index: index,
              child: TactileCard(
                  child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                              width: 74,
                              child: MediaPoster(item.poster,
                                  instance: widget.instance, prefix: prefix)),
                          const SizedBox(width: 12),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(item.title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                                Text(
                                    [
                                      if (item.originalTitle.isNotEmpty)
                                        item.originalTitle,
                                      if (item.year != null) '${item.year}',
                                      if (item.episodeCount != null)
                                        '${item.episodeCount} 集'
                                    ].join(' · '),
                                    style:
                                        TextStyle(color: colors.textSecondary)),
                                if (item.overview.isNotEmpty)
                                  Text(item.overview,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 6),
                                FilledButton.tonal(
                                    onPressed: _acquiring
                                        ? null
                                        : () => _acquire(item: item),
                                    child: Text(item.reserve
                                        ? '预定'
                                        : item.type != 'movie' &&
                                                item.seasonNumbers.isNotEmpty
                                            ? '选季获取'
                                            : '获取')),
                              ])),
                        ],
                      ))),
            ),
          ),
      ],
    ]);
  }
}
