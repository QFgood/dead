import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/shell_motion.dart';
import '../../../../core/widgets/tactile_card.dart';
import '../../data/models/scout_schedule.dart';
import '../scout_providers.dart';
import 'media_poster_card.dart';
import 'scout_feedback.dart';

class ScoutWeeklySchedule extends ConsumerStatefulWidget {
  const ScoutWeeklySchedule({
    super.key,
    required this.instance,
    required this.settings,
    required this.openWork,
  });

  final ScoutInstance instance;
  final VoidCallback settings;
  final void Function(ScoutScheduleItem, Object) openWork;

  @override
  ConsumerState<ScoutWeeklySchedule> createState() =>
      _ScoutWeeklyScheduleState();
}

class _ScoutWeeklyScheduleState extends ConsumerState<ScoutWeeklySchedule> {
  static const _weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  static const _anchor = 100000;
  late final DateTime _origin;
  late DateTime _weekStart;
  late int _dayIndex;
  late int _pageIndex;
  late final PageController _pages;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _dayIndex = now.weekday - 1;
    _origin = _weekStart = scoutScheduleDay(now, -_dayIndex);
    _pageIndex = _anchor + _dayIndex;
    _pages = PageController(initialPage: _pageIndex, keepPage: false);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _today(DateTime now) {
    final delta = DateTime.utc(now.year, now.month, now.day)
        .difference(DateTime.utc(_origin.year, _origin.month, _origin.day))
        .inDays;
    _goToPage(_anchor + delta);
  }

  void _goToPage(int page) {
    if (_pages.hasClients) _pages.jumpToPage(page);
  }

  void _pageChanged(int index) {
    final date = scoutScheduleDay(_origin, index - _anchor);
    setState(() {
      _pageIndex = index;
      _dayIndex = date.weekday - 1;
      _weekStart = scoutScheduleDay(date, -_dayIndex);
    });
  }

  @override
  Widget build(BuildContext context) {
    final key = (widget.instance, _weekStart);
    final week = ref.watch(scoutScheduleProvider(key));
    final byDate = {
      for (final day in week.valueOrNull ?? const <ScoutScheduleDay>[])
        day.date: day.items
    };
    final now = DateTime.now();
    final today = scoutScheduleDate(now);
    final selectedDate =
        scoutScheduleDate(scoutScheduleDay(_weekStart, _dayIndex));
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final padding = shellListPadding(context, top: 0);
    final prefix =
        ref.watch(scoutPosterPrefixProvider(widget.instance)).valueOrNull ??
            'https://image.tmdb.org/t/p/w342';
    final lastDay = scoutScheduleDay(_weekStart, 6);

    return Column(children: [
      Padding(
        padding: EdgeInsets.symmetric(horizontal: padding.left),
        child: Column(children: [
          Row(children: [
            IconButton(
              tooltip: '上周',
              onPressed: () => _goToPage(_pageIndex - 7),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                  '${_weekStart.year} · ${_weekStart.month}/${_weekStart.day}–${lastDay.month}/${lastDay.day}',
                  style: theme.textTheme.titleSmall,
                  textAlign: TextAlign.center),
            ),
            if (selectedDate != today)
              TextButton(
                  onPressed: () => _today(now), child: const Text('回今天')),
            IconButton(
              tooltip: '下周',
              onPressed: () => _goToPage(_pageIndex + 7),
              icon: const Icon(Icons.chevron_right),
            ),
          ]),
          Row(
              children: List.generate(7, (index) {
            final date = scoutScheduleDay(_weekStart, index);
            final dateKey = scoutScheduleDate(date);
            final selected = index == _dayIndex;
            final label =
                '${_weekdays[index]} ${date.day}${dateKey == today ? ' 今天' : ''}';
            return Expanded(
              child: Semantics(
                key: ValueKey('scout-schedule-date-$dateKey'),
                button: true,
                selected: selected,
                label: label,
                onTap: () => _goToPage(_pageIndex - _dayIndex + index),
                excludeSemantics: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Material(
                    color:
                        selected ? colors.primaryContainer : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _goToPage(_pageIndex - _dayIndex + index),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(children: [
                          Text(_weekdays[index],
                              style: theme.textTheme.labelSmall?.copyWith(
                                  color: selected
                                      ? colors.onPrimaryContainer
                                      : colors.onSurfaceVariant)),
                          Text('${date.day}',
                              style: theme.textTheme.titleMedium?.copyWith(
                                  color: selected
                                      ? colors.onPrimaryContainer
                                      : dateKey == today
                                          ? colors.primary
                                          : colors.onSurface)),
                          const SizedBox(height: 3),
                          SizedBox.square(
                            dimension: 5,
                            child: (byDate[dateKey]?.isNotEmpty ?? false)
                                ? DecoratedBox(
                                    decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: selected
                                            ? colors.onPrimaryContainer
                                            : colors.primary))
                                : null,
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            );
          })),
        ]),
      ),
      const SizedBox(height: 10),
      Expanded(
        child: PageView.builder(
          key: const ValueKey('scout-schedule-pages'),
          controller: _pages,
          onPageChanged: _pageChanged,
          itemBuilder: (context, index) {
            final date =
                scoutScheduleDate(scoutScheduleDay(_origin, index - _anchor));
            final entries = byDate[date] ?? const <ScoutScheduleItem>[];
            final Widget list;
            if (week.hasError || week.isLoading && !week.hasValue) {
              list = ListView(
                padding: padding,
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  ScoutFeedback(
                    error: week.error,
                    instance: widget.instance,
                    settings: widget.settings,
                    retry: () => ref.invalidate(scoutScheduleProvider(key)),
                  )
                ],
              );
            } else if (entries.isEmpty) {
              list = ListView(
                  padding: padding,
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 44),
                      child: Center(
                          child: Text('当天没有剧集更新',
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(color: colors.onSurfaceVariant))),
                    ),
                  ]);
            } else {
              list = ListView.builder(
                key: ValueKey(date),
                padding: padding,
                physics: const AlwaysScrollableScrollPhysics(),
                cacheExtent: 400,
                addRepaintBoundaries: false,
                itemCount: entries.length,
                itemBuilder: (context, row) {
                  final item = entries[row];
                  final tag = ('schedule', date, item.libraryId, row);
                  return RepaintBoundary(
                      child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _EpisodeCard(
                        heroTag: tag,
                        item: item,
                        today: today,
                        now: now,
                        instance: widget.instance,
                        prefix: prefix,
                        onTap: () => widget.openWork(item, tag)),
                  ));
                },
              );
            }
            return RefreshIndicator(
              onRefresh: () =>
                  ref.read(scoutScheduleProvider(key).notifier).refresh(),
              child: list,
            );
          },
        ),
      ),
    ]);
  }
}

class _EpisodeCard extends StatelessWidget {
  const _EpisodeCard(
      {required this.item,
      required this.today,
      required this.now,
      required this.instance,
      required this.prefix,
      required this.heroTag,
      required this.onTap});
  final Object heroTag;

  final ScoutScheduleItem item;
  final String today, prefix;
  final DateTime now;
  final ScoutInstance instance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final unaired = item.airingAt?.isAfter(now) ?? item.upcoming;
    final soon = !item.obtained && unaired;
    final status = item.obtained
        ? '已获取'
        : soon
            ? '未播出'
            : item.aired ||
                    item.airDate.compareTo(today) < 0 ||
                    item.airingAt != null
                ? '已播出'
                : '待获取';
    final statusColor = item.obtained
        ? theme.brightness == Brightness.dark
            ? Colors.green.shade300
            : Colors.green.shade800
        : soon
            ? colors.onSurfaceVariant
            : colors.primary;
    final time = item.isAniList && item.airTime.isNotEmpty
        ? item.airTime
        : item.airDate == today
            ? '今日更新'
            : item.airDate;
    return TactileCard(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(11),
        child: Row(children: [
          SizedBox(
              width: 46,
              child: Hero(
                  tag: heroTag,
                  child: MediaPoster(item.poster,
                      instance: instance, prefix: prefix, cacheWidth: 240))),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall),
                Text('第 ${item.seasonNumber} 季 · 第 ${item.episodeNumber} 集',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant)),
                if (item.episodeTitle.isNotEmpty)
                  Text(item.episodeTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall),
                const SizedBox(height: 4),
                Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6)),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 2),
                            child: Text(item.isAniList ? 'AniList' : 'TMDB',
                                style: theme.textTheme.labelSmall)),
                      ),
                      Text(time,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: colors.onSurfaceVariant)),
                    ]),
              ])),
          const SizedBox(width: 6),
          DecoratedBox(
            decoration: BoxDecoration(
                color: statusColor.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(8)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text(status,
                  style:
                      theme.textTheme.labelSmall?.copyWith(color: statusColor)),
            ),
          ),
        ]),
      ),
    );
  }
}
