import 'package:dockdesk/core/widgets/dock_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/widgets/shell_motion.dart';
import '../../../../core/widgets/tactile_card.dart';
import '../../../../core/storage/prefs_store.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../../../features/auth/presentation/auth_controller.dart';
import '../../data/models/scout_activity.dart';
import '../scout_providers.dart';
import '../widgets/scout_feedback.dart';

class ScoutNotificationsTab extends ConsumerWidget {
  const ScoutNotificationsTab(
      {super.key, required this.instance, required this.settings});
  final ScoutInstance instance;
  final VoidCallback settings;

  Future<void> _markRead(WidgetRef ref, List<ScoutNotification> notes) async {
    final node = ref.read(authProvider)?.id ?? '';
    final dates = [
      ...notes.map((note) => note.createdAt).whereType<DateTime>(),
      ...ref.read(scoutBadgeProvider(instance)).valueOrNull ??
          const <DateTime>[],
      if (ref.read(scoutReadProvider(instance)).valueOrNull
          case final DateTime lastRead)
        lastRead,
    ]..sort();
    if (dates.isEmpty) return;
    await ref.read(prefsStoreProvider).write(
        scoutPreferenceKey(node, instance, 'read'),
        dates.last.toUtc().toIso8601String());
    ref.invalidate(scoutReadProvider(instance));
  }

  String _day(DateTime? date, DateTime now) {
    if (date == null) return '日期未知';
    final local = date.toLocal();
    if (DateUtils.isSameDay(local, now)) return '今天';
    if (DateUtils.isSameDay(
        local, DateTime(now.year, now.month, now.day - 1))) {
      return '昨天';
    }
    return DateFormat('yyyy-MM-dd').format(local);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(scoutNotificationsProvider(instance));
    final readAt = ref.watch(scoutReadProvider(instance)).valueOrNull;
    final colors = AppColors.of(context);
    final now = DateTime.now();
    final padding = shellListPadding(context);
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(scoutBadgeProvider(instance));
        ref.invalidate(scoutNotificationsProvider(instance));
        try {
          await ref.read(scoutNotificationsProvider(instance).future);
        } catch (_) {}
      },
      child: CustomScrollView(scrollCacheExtent: const ScrollCacheExtent.pixels(800), slivers: [
        SliverPadding(
            padding: padding.copyWith(bottom: 0),
            sliver: SliverToBoxAdapter(
                child: Row(children: [
              Expanded(
                  child: Text('动态与通知',
                      style: Theme.of(context).textTheme.headlineSmall)),
              DockTextButton(
                  onPressed: notes.valueOrNull?.isNotEmpty == true
                      ? () async {
                          try {
                            await _markRead(ref, notes.value!);
                          } catch (error) {
                            if (context.mounted) showFailure(context, error);
                          }
                        }
                      : null,
                  child: const Text('全部标记已读')),
            ]))),
        SliverPadding(
            padding: padding.copyWith(top: 0),
            sliver: notes.when(
              loading: () => const SliverToBoxAdapter(child: ScoutFeedback()),
              error: (error, _) => SliverToBoxAdapter(
                  child: ScoutFeedback(
                      error: error,
                      instance: instance,
                      settings: settings,
                      retry: () => ref
                          .invalidate(scoutNotificationsProvider(instance)))),
              data: (items) {
                final sorted = [...items]..sort((a, b) =>
                    (b.createdAt?.millisecondsSinceEpoch ?? 0)
                        .compareTo(a.createdAt?.millisecondsSinceEpoch ?? 0));
                final groups = <String, List<ScoutNotification>>{};
                for (final item in sorted) {
                  groups
                      .putIfAbsent(_day(item.createdAt, now), () => [])
                      .add(item);
                }
                if (items.isEmpty) {
                  return const SliverToBoxAdapter(
                      child: TactileCard(child: ListTile(title: Text('暂无动态'))));
                }
                final rows = <Object>[
                  for (final entry in groups.entries) ...[
                    entry.key,
                    ...entry.value
                  ],
                ];
                return SliverList.builder(
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    if (row is String) return SectionTitle(row);
                    final item = row as ScoutNotification;
                    return Padding(
                        padding: const EdgeInsets.only(bottom: 9),
                        child: TactileCard(
                            child: ListTile(
                          leading: Icon(Icons.notifications_none,
                              color: item.createdAt != null &&
                                      (readAt == null ||
                                          item.createdAt!.isAfter(readAt))
                                  ? colors.primary
                                  : colors.textSecondary),
                          title: Text(item.title),
                          subtitle: Text([
                            if (item.createdAt != null)
                              DateFormat('HH:mm')
                                  .format(item.createdAt!.toLocal()),
                            if (item.body.isNotEmpty) item.body
                          ].join(' · ')),
                        )));
                  },
                );
              },
            )),
      ]),
    );
  }
}
