import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/app_widgets.dart';
import '../../../../core/widgets/shell_motion.dart';
import '../../../../core/widgets/surface_card.dart';
import '../../../../core/network/network_exceptions.dart';
import '../../../../features/generic_docker/presentation/in_app_webview_page.dart';
import '../../data/models/scout_library_item.dart';
import '../scout_calendar_date.dart';
import '../scout_providers.dart';
import 'media_poster_card.dart';
import 'scout_feedback.dart';

class ScoutMediaDetailPage extends ConsumerStatefulWidget {
  const ScoutMediaDetailPage(
      {super.key,
      required this.instance,
      required this.items,
      required this.heroTag,
      this.preview = false,
      this.previewAction,
      this.onCleaned});
  final bool preview;
  final Widget? previewAction;
  final ScoutInstance instance;
  final List<ScoutLibraryItem> items;
  final Object heroTag;
  final VoidCallback? onCleaned;

  @override
  ConsumerState<ScoutMediaDetailPage> createState() =>
      _ScoutMediaDetailPageState();
}

class _ScoutMediaDetailPageState extends ConsumerState<ScoutMediaDetailPage> {
  final _retrying = <String>{};
  final _feedback = TextEditingController();
  bool _sending = false;
  bool _cleaning = false;
  String? _agentResult;
  Timer? _progressPoll;

  @override
  void dispose() {
    _progressPoll?.cancel();
    _feedback.dispose();
    super.dispose();
  }

  Future<void> _cleanup(ScoutLibraryItem item) async {
    final id = item.libraryId;
    if (_cleaning || id == null) return;
    final seasonOnly =
        item.media.anilistId != null && item.metadataAniListId != null;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('确认手动清理？'),
        content: Text(
            seasonOnly
                ? '清理第 ${item.seasonNumber} 季的夸克网盘文件，并将该季移出媒体库。此操作无法撤销。'
                : '清理巡影记录的夸克网盘文件，并将该作品移出媒体库。此操作无法撤销。',
            style: Theme.of(context).textTheme.bodyMedium),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消')),
          TextButton(
              style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('确认清理')),
        ],
      ),
    );
    if (!mounted || confirmed != true || _cleaning) return;
    setState(() => _cleaning = true);
    try {
      final client =
          await ref.read(scoutClientProvider(widget.instance).future);
      final result = await client.cleanupWork(id, item.storageId);
      if (!mounted) return;
      if (result['status'] != 'cleaned') {
        throw const NetworkException('清理未完成，请稍后重试。');
      }
      refreshScout(ref, widget.instance);
      showMessage(context, seasonOnly ? '该季已清理并移出媒体库。' : '清理完成，已移出媒体库。');
      widget.onCleaned?.call();
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) showFailure(context, error);
    } finally {
      if (mounted) setState(() => _cleaning = false);
    }
  }

  Future<void> _retry(ScoutLibraryItem item) async {
    final id = item.libraryId;
    if (id == null || !_retrying.add(id)) return;
    setState(() {});
    try {
      final client =
          await ref.read(scoutClientProvider(widget.instance).future);
      final result = await client.retryWork(id, item.storageId);
      if (!mounted) return;
      refreshScout(ref, widget.instance);
      showMessage(context, jsonString(result['message'], '该作品已加入补缺队列'));
    } catch (error) {
      if (mounted) showFailure(context, error);
    } finally {
      if (mounted) setState(() => _retrying.remove(id));
    }
  }

  Future<void> _send(ScoutLibraryItem item) async {
    final message = _feedback.text.trim();
    final id = item.libraryId;
    if (_sending || id == null || message.isEmpty) return;
    setState(() {
      _sending = true;
      _agentResult = null;
    });
    try {
      final client =
          await ref.read(scoutClientProvider(widget.instance).future);
      final result = await client.refetchWork(id, item.storageId, message);
      if (!mounted) return;
      _feedback.clear();
      setState(
          () => _agentResult = jsonString(result['message'], 'Agent 换源任务已入队'));
      refreshScout(ref, widget.instance);
    } catch (error) {
      if (mounted) {
        setState(() => _agentResult = NetworkException.describeRequest(error));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _spinner(BuildContext context) => SizedBox.square(
      dimension: 16,
      child: CircularProgressIndicator(
          strokeWidth: 2,
          value: MediaQuery.disableAnimationsOf(context) ? .65 : null));

  @override
  Widget build(BuildContext context) {
    final first = widget.items.first;
    final media = first.media;
    final instance = widget.instance;
    final libraryState =
        widget.preview ? null : ref.watch(scoutLibraryProvider(instance));
    final library = libraryState?.valueOrNull;
    final fresh = library
        ?.where((item) =>
            item.media.key == media.key && item.storageId == first.storageId)
        .toList();
    final items = [...(fresh == null || fresh.isEmpty ? widget.items : fresh)]
      ..sort((a, b) => (a.seasonNumber ?? 0).compareTo(b.seasonNumber ?? 0));
    final seasonCleanup = media.anilistId != null &&
        items.length > 1 &&
        items.any((item) => item.metadataAniListId != null);
    if (libraryState?.isLoading == false) {
      if (items.any((item) => item.acquiring)) {
        _progressPoll ??= Timer.periodic(const Duration(seconds: 6), (_) {
          if (mounted && ModalRoute.of(context)?.isCurrent == true) {
            ref.invalidate(scoutLibraryProvider(instance));
          }
        });
      } else {
        _progressPoll?.cancel();
        _progressPoll = null;
      }
    }
    final feedbackTarget = items
        .where((item) => item.libraryId != null && item.obtainedCount > 0)
        .firstOrNull;
    final cleanupTarget =
        items.where((item) => item.libraryId != null).firstOrNull;
    final display = items.first;
    final releaseLabel = display.upcoming
        ? ScoutReleaseStatus.upcoming.label
        : display.releaseStatus.label;
    final prefix = ref.watch(scoutPosterPrefixProvider(instance)).valueOrNull ??
        'https://image.tmdb.org/t/p/w342';
    final mock =
        ref.watch(scoutClientProvider(instance)).valueOrNull?.isMock ?? false;
    final path = media.anilistId != null
        ? '/anime/anilist/${media.anilistId}'
        : media.tmdbId != null
            ? '/show/${media.tmdbId}'
            : null;
    final padding = shellListPadding(context);
    return Scaffold(
      appBar: AppBar(title: const Text('作品详情')),
      body: CustomScrollView(scrollCacheExtent: const ScrollCacheExtent.pixels(400), slivers: [
        SliverPadding(
            padding: padding.copyWith(bottom: 0),
            sliver: SliverList.list(children: [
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
                                      cacheWidth: 360,
                                      instance: instance,
                                      prefix: prefix))),
                          const SizedBox(width: 14),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(media.title,
                                    style:
                                        Theme.of(context).textTheme.titleLarge),
                                Text([
                                  first.category,
                                  if (media.year != null) '${media.year}'
                                ].join(' · ')),
                                Text(releaseLabel),
                                if (media.originalTitle.isNotEmpty)
                                  Text(media.originalTitle),
                                if (media.overview.isNotEmpty)
                                  Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: Text(media.overview)),
                              ])),
                        ],
                      ))),
              if (widget.previewAction case final action?) action,
              if (!widget.preview) const SectionTitle('获取进度'),
              if (!widget.preview && !seasonCleanup)
                _CleanupInfo(item: display),
              const SizedBox(height: 12),
            ])),
        SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: padding.left),
            sliver: SliverList.builder(
              itemCount: widget.preview ? 0 : items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  media.type == 'movie' ||
                                          item.seasonNumber == null
                                      ? item.statusLabel
                                      : '第 ${item.seasonNumber} 季 · ${item.statusLabel}',
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 8),
                              LinearProgressIndicator(value: item.progress),
                              const SizedBox(height: 6),
                              Text(
                                  '${item.obtainedCount} / ${item.totalEpisodes}'),
                              if (item.missingAired.isNotEmpty)
                                Wrap(spacing: 6, children: [
                                  for (final episode in item.missingAired)
                                    Chip(label: Text(episode)),
                                ]),
                              if (item.needsRetry && item.libraryId != null)
                                FilledButton.icon(
                                  onPressed: _retrying.contains(item.libraryId)
                                      ? null
                                      : () => _retry(item),
                                  icon: _retrying.contains(item.libraryId)
                                      ? _spinner(context)
                                      : const Icon(Icons.refresh_rounded),
                                  label: Text(_retrying.contains(item.libraryId)
                                      ? '重试中...'
                                      : '一键重试'),
                                ),
                              if (seasonCleanup) ...[
                                const SizedBox(height: 8),
                                _CleanupInfo(item: item),
                                if (item.libraryId != null)
                                  OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                        foregroundColor: Theme.of(context)
                                            .colorScheme
                                            .error),
                                    onPressed:
                                        _cleaning ? null : () => _cleanup(item),
                                    child: Text('清理第 ${item.seasonNumber} 季'),
                                  ),
                              ],
                            ],
                          ))),
                );
              },
            )),
        SliverPadding(
          padding: padding.copyWith(top: 0),
          sliver: SliverList.list(children: [
            if (feedbackTarget != null) ...[
              const SizedBox(height: 8),
              SurfaceCard(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('向 Agent 反馈问题 / 重新获取',
                            style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _feedback,
                          minLines: 3,
                          maxLines: 5,
                          maxLength: 500,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            hintText: '描述影片问题，如：画质太模糊、缺少中文字幕、资源错误、缺集...',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        Wrap(spacing: 8, runSpacing: 4, children: [
                          for (final label in ['画质不佳', '无中字', '资源不对', '缺集/损坏'])
                            ActionChip(
                                label: Text(label),
                                onPressed: _sending
                                    ? null
                                    : () {
                                        setState(() {
                                          final current = _feedback.text.trim();
                                          _feedback.text = current.isEmpty
                                              ? label
                                              : '$current，$label';
                                          _feedback.selection =
                                              TextSelection.collapsed(
                                                  offset:
                                                      _feedback.text.length);
                                        });
                                      }),
                        ]),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _sending || _feedback.text.trim().isEmpty
                              ? null
                              : () => _send(feedbackTarget),
                          icon: _sending
                              ? _spinner(context)
                              : const Icon(Icons.send_outlined),
                          label: Text(_sending ? '发送中...' : '发送给 Agent 重新获取'),
                        ),
                        if (_agentResult case final message?)
                          Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(message)),
                      ]),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (!seasonCleanup && cleanupTarget != null)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error),
                  onPressed: _cleaning ? null : () => _cleanup(cleanupTarget),
                  icon: _cleaning
                      ? _spinner(context)
                      : const Icon(Icons.delete_outline_rounded),
                  label: Text(_cleaning ? '正在清理…' : '手动清理'),
                ),
              ),
            if (path != null)
              OutlinedButton.icon(
                  onPressed: () => openWebPanel(
                      context, media.title, '${instance.url}$path',
                      mock: mock),
                  icon: const Icon(Icons.open_in_browser),
                  label: const Text('在原版 Web 页查看详情')),
          ]),
        ),
      ]),
    );
  }
}

class _CleanupInfo extends StatelessWidget {
  const _CleanupInfo({required this.item});

  final ScoutLibraryItem item;

  @override
  Widget build(BuildContext context) {
    final completed = item.upcoming ? null : item.completedAt;
    final scheduled = item.scheduledCleanupAt;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (completed == null)
              const Text('预计清理：未完整获取，暂不计算')
            else ...[
              Text('完整获取时间：${scoutCalendarDate(completed)}'),
              if (scheduled == null)
                const Text('预计清理：自动清理已关闭')
              else
                Text('预计清理日期：${scoutCalendarDate(scheduled)}'
                    '${item.cleanupRemainingDays == null ? '' : '（剩余 ${item.cleanupRemainingDays} 天）'}'),
            ],
          ],
        ),
      ),
    );
  }
}
