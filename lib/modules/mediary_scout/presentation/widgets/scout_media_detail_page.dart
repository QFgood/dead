import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/app_widgets.dart';
import '../../../../core/widgets/shell_motion.dart';
import '../../../../features/generic_docker/presentation/in_app_webview_page.dart';
import '../../data/models/scout_library_item.dart';
import '../scout_providers.dart';
import 'media_poster_card.dart';
import 'scout_feedback.dart';

class ScoutMediaDetailPage extends ConsumerStatefulWidget {
  const ScoutMediaDetailPage(
      {super.key,
      required this.instance,
      required this.items,
      required this.heroTag});
  final ScoutInstance instance;
  final List<ScoutLibraryItem> items;
  final Object heroTag;

  @override
  ConsumerState<ScoutMediaDetailPage> createState() =>
      _ScoutMediaDetailPageState();
}

class _ScoutMediaDetailPageState extends ConsumerState<ScoutMediaDetailPage> {
  bool _busy = false;

  Future<void> _acquire(ScoutLibraryItem item) async {
    setState(() => _busy = true);
    try {
      final client =
          await ref.read(scoutClientProvider(widget.instance).future);
      if (!mounted) return;
      final storage =
          item.storageId ?? ref.read(scoutStorageProvider(widget.instance));
      final result = await client.acquire(item.media.acquireParameters(
          season: item.media.type == 'movie' ? null : item.seasonNumber,
          storageId: storage));
      if (!mounted) return;
      refreshScout(ref, widget.instance);
      showMessage(context, result.message.isEmpty ? '获取请求已提交' : result.message);
    } catch (error) {
      if (mounted) showFailure(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.items.first;
    final media = first.media;
    final instance = widget.instance;
    final prefix = ref.watch(scoutPosterPrefixProvider(instance)).valueOrNull ??
        'https://image.tmdb.org/t/p/w342';
    final mock =
        ref.watch(scoutClientProvider(instance)).valueOrNull?.isMock ?? false;
    final path = media.anilistId != null
        ? '/anime/anilist/${media.anilistId}'
        : media.tmdbId != null
            ? '/show/${media.tmdbId}'
            : null;
    return Scaffold(
      appBar: AppBar(title: const Text('作品详情')),
      body: ListView(padding: shellListPadding(context), children: [
        Card(
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                        width: 96,
                        child: Hero(
                            tag: widget.heroTag,
                            child: MediaPoster(media.poster,
                                instance: instance, prefix: prefix))),
                    const SizedBox(width: 14),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(media.title,
                              style: Theme.of(context).textTheme.titleLarge),
                          Text([
                            first.category,
                            if (media.year != null) '${media.year}'
                          ].join(' · ')),
                          if (media.originalTitle.isNotEmpty)
                            Text(media.originalTitle),
                          if (media.overview.isNotEmpty)
                            Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(media.overview)),
                        ])),
                  ],
                ))),
        const SectionTitle('获取进度'),
        for (final item in widget.items)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            media.type == 'movie' || item.seasonNumber == null
                                ? item.statusLabel
                                : '第 ${item.seasonNumber} 季 · ${item.statusLabel}',
                            style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(value: item.progress),
                        const SizedBox(height: 6),
                        Text('${item.obtainedCount} / ${item.totalEpisodes}'),
                        if (item.missingAired.isNotEmpty)
                          Wrap(spacing: 6, children: [
                            for (final episode in item.missingAired)
                              Chip(label: Text(episode)),
                          ]),
                        FilledButton.tonal(
                            onPressed: _busy ? null : () => _acquire(item),
                            child: Text(
                                item.missingAired.isEmpty ? '重新发起获取' : '一键补缺')),
                      ],
                    ))),
          ),
        if (path != null)
          OutlinedButton.icon(
              onPressed: () => openWebPanel(
                  context, media.title, '${instance.url}$path',
                  mock: mock),
              icon: const Icon(Icons.open_in_browser),
              label: const Text('在原版 Web 页查看详情')),
      ]),
    );
  }
}
