import 'package:dockdesk/core/widgets/dock_button.dart';
import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/shell_motion.dart';
import '../../../../core/widgets/tactile_card.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../data/models/scout_activity.dart';
import '../scout_providers.dart';
import '../widgets/scout_feedback.dart';

class ScoutActivityTab extends ConsumerStatefulWidget {
  const ScoutActivityTab(
      {super.key,
      required this.instance,
      required this.visible,
      required this.storage,
      required this.settings});
  final ScoutInstance instance;
  final bool visible;
  final String? storage;
  final VoidCallback settings;

  @override
  ConsumerState<ScoutActivityTab> createState() => _ScoutActivityTabState();
}

class _ScoutActivityTabState extends ConsumerState<ScoutActivityTab> {
  Timer? _timer;
  late final AppLifecycleListener _lifecycle;
  bool _foreground = true, _current = false, _busy = false;
  int _generation = 0;
  ScoutActivityFeed? _feed;
  Object? _error;

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(onStateChange: (state) {
      _foreground = state == AppLifecycleState.resumed;
      _polling();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _current = ModalRoute.isCurrentOf(context) ?? true;
    _polling();
  }

  @override
  void didUpdateWidget(covariant ScoutActivityTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed = oldWidget.storage != widget.storage ||
        oldWidget.instance != widget.instance;
    if (changed) {
      _generation++;
      _busy = false;
      _feed = null;
      _error = null;
      _timer?.cancel();
      _timer = null;
    }
    _polling();
  }

  void _polling() {
    if (!_foreground || !_current || !widget.visible) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    if (_timer != null) return;
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _load());
    scheduleMicrotask(() {
      if (mounted && _timer != null) _load();
    });
  }

  Future<void> _load() async {
    if (_busy) return;
    _busy = true;
    final generation = _generation;
    try {
      final client =
          await ref.read(scoutClientProvider(widget.instance).future);
      if (!mounted || generation != _generation) return;
      final feed = await client.activity(widget.storage);
      if (mounted && generation == _generation) {
        final previous = _feed;
        if (_error == null &&
            previous != null &&
            previous.canManage == feed.canManage &&
            _sameRows(previous.paused, feed.paused) &&
            _sameRows(previous.active, feed.active) &&
            _sameRows(previous.recent, feed.recent)) {
          _feed = feed;
          return;
        }
        setState(() {
          _feed = feed;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted && generation == _generation) setState(() => _error = error);
    } finally {
      if (generation == _generation) _busy = false;
    }
  }

  bool _sameRows(List<ScoutActivity> previous, List<ScoutActivity> next) {
    if (previous.length != next.length) return false;
    for (var i = 0; i < next.length; i++) {
      final before = previous[i];
      final after = next[i];
      if ((
                before.id,
                before.storageId,
                before.title,
                before.status,
                before.seasonLabel,
                before.position,
                before.missing,
                before.percent,
                before.step
              ) !=
              (
                after.id,
                after.storageId,
                after.title,
                after.status,
                after.seasonLabel,
                after.position,
                after.missing,
                after.percent,
                after.step
              ) ||
          !listEquals(before.seasons, after.seasons)) {
        return false;
      }
    }
    return true;
  }

  bool _submitting = false;

  Future<void> _resolveMissing(ScoutActivity item, bool cancel) async {
    if (_submitting) return;
    if (cancel && !await confirmAction(context, '取消获取',
        '停止追踪「${item.title}」${item.seasonLabel}？已保存的文件会保留。',
        destructive: true, action: '取消获取')) {
      return;
    }
    if (!mounted || _submitting) return;
    setState(() => _submitting = true);
    try {
      final client = await ref.read(scoutClientProvider(widget.instance).future);
      final result = cancel
          ? await client.cancelAcquisition(item.id, item.storageId)
          : await client.retryWork(item.id, item.storageId);
      if (!mounted) return;
      _generation++;
      _busy = false;
      refreshScout(ref, widget.instance);
      showMessage(context, cancel ? '已取消获取' : result['message']?.toString() ?? '已提交获取任务');
      await _load();
    } catch (error) {
      if (mounted) showFailure(context, error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _manage(ScoutActivity item, {required bool cancel}) async {
    if (cancel &&
        !await confirmAction(context, '取消排队任务', '取消「${item.title}」的获取请求？',
            destructive: true, action: '取消任务')) {
      return;
    }
    if (!mounted) return;
    try {
      final client =
          await ref.read(scoutClientProvider(widget.instance).future);
      if (cancel) {
        await client.cancel(item.id);
      } else {
        await client.retry(item.id);
      }
      if (!mounted) return;
      _generation++;
      _busy = false;
      await _load();
      if (mounted) {
        refreshScout(ref, widget.instance);
        showMessage(context, cancel ? '排队任务已取消' : '任务已重新排队');
      }
    } catch (error) {
      if (mounted) showFailure(context, error);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final feed = _feed;
    final active = feed?.active.where((item) => !item.queued).toList() ??
        const <ScoutActivity>[];
    final queued = feed?.active.where((item) => item.queued).toList() ??
        const <ScoutActivity>[];
    final colors = AppColors.of(context);
    final padding = shellListPadding(context);
    return CustomScrollView(scrollCacheExtent: const ScrollCacheExtent.pixels(800), slivers: [
      SliverPadding(
          padding: padding.copyWith(bottom: 0),
          sliver: SliverList.list(children: [
            Row(children: [
              Expanded(
                  child: Text('活动队列',
                      style: Theme.of(context).textTheme.headlineSmall)),
              DockIconButton(filled: true,
                  tooltip: '刷新活动',
                  onPressed: _load,
                  icon: const Icon(Icons.refresh)),
            ]),
            if (_error != null)
              ScoutFeedback(
                  error: _error,
                  instance: widget.instance,
                  retry: _load,
                  settings: widget.settings),
            if (feed == null && _error == null) const ScoutFeedback(),
          ])),
      if (feed != null) ...[
        if (feed.paused.isNotEmpty) ...[
          _heading(padding, '缺失 · 需手动处理', null),
          SliverPadding(
            padding: padding.copyWith(top: 0, bottom: 0),
            sliver: SliverList.list(children: [
              for (final item in feed.paused)
                _ActivityCard(item: item, detail: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.step),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      DockPrimaryButton(
                        onPressed: _submitting ? null : () => _resolveMissing(item, false),
                        child: const Text('手动获取')),
                      DockSecondaryButton(
                        onPressed: _submitting ? null : () => _resolveMissing(item, true),
                        child: const Text('取消获取')),
                    ]),
                  ],
                )),
            ]),
          ),
        ],
        _heading(padding, '获取中', active.isEmpty ? '暂无获取中的任务' : null),
        SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: padding.left),
            sliver: SliverList.builder(
              addRepaintBoundaries: false,
              itemCount: active.length,
              itemBuilder: (context, index) {
                final item = active[index];
                return _ActivityCard(
                    item: item,
                    detail: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (item.percent case final percent?) ...[
                            const SizedBox(height: 8),
                            LinearProgressIndicator(
                              value: percent.clamp(0, 100) / 100,
                              borderRadius: BorderRadius.circular(30),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text([
                            if (item.percent != null) '${item.percent}%',
                            if (item.step.isNotEmpty)
                              item.step
                            else if (item.percent == null)
                              '正在获取',
                          ].join(' · ')),
                        ]));
              },
            )),
        _heading(padding, '排队中', queued.isEmpty ? '队列为空' : null),
        SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: padding.left),
            sliver: SliverList.builder(
              addRepaintBoundaries: false,
              itemCount: queued.length,
              itemBuilder: (context, index) {
                final item = queued[index];
                return _ActivityCard(
                    item: item,
                    detail: Wrap(
                        spacing: 12,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (item.position case final position?)
                            Text('第 $position 位'),
                          ListEndBadge(child: Text('缺 ${item.missing} 集')),
                          if (feed.canManage && item.id.isNotEmpty)
                            DockTextButton(destructive: true,
                                onPressed: () => _manage(item, cancel: true),
                                child: const Text('取消')),
                        ]));
              },
            )),
        _heading(padding, '近期完成', feed.recent.isEmpty ? '暂无完成记录' : null),
        SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: padding.left),
            sliver: SliverList.builder(
              addRepaintBoundaries: false,
              itemCount: feed.recent.length,
              itemBuilder: (context, index) {
                final item = feed.recent[index];
                return _ActivityCard(
                    item: item,
                    detail: Wrap(
                        spacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Chip(
                              label: Text(item.failed
                                  ? '失败'
                                  : item.status == 'cancelled'
                                      ? '已取消'
                                      : '已完成'),
                              side: BorderSide(
                                  color: item.failed
                                      ? colors.statusError
                                      : colors.borderSubtle)),
                          if (item.failed &&
                              feed.canManage &&
                              item.id.isNotEmpty)
                            DockTextButton(
                                onPressed: () => _manage(item, cancel: false),
                                child: const Text('重试')),
                        ]));
              },
            )),
      ],
      SliverToBoxAdapter(child: SizedBox(height: padding.bottom)),
    ]);
  }

  Widget _heading(EdgeInsets padding, String title, String? empty) =>
      SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: padding.left),
        sliver: SliverList.list(children: [
          SectionTitle(title),
          if (empty != null) ListTile(title: Text(empty)),
        ]),
      );
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({required this.item, required this.detail});
  final ScoutActivity item;
  final Widget detail;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: RepaintBoundary(
          key: ValueKey(item.id),
          child: TactileCard(
              child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.title,
                          style: Theme.of(context).textTheme.titleMedium),
                      if (item.seasonLabel.isNotEmpty)
                        Text(item.seasonLabel)
                      else if (item.seasons.isNotEmpty)
                        Text('第 ${item.seasons.join('/')} 季'),
                      detail,
                    ],
                  ))),
        ),
      );
}
