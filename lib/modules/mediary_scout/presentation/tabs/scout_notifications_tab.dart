import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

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
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(scoutBadgeProvider(instance));
        ref.invalidate(scoutNotificationsProvider(instance));
        try {
          await ref.read(scoutNotificationsProvider(instance).future);
        } catch (_) {}
      },
      child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              Expanded(
                  child: Text('动态与通知',
                      style: Theme.of(context).textTheme.headlineSmall)),
              TextButton(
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
            ]),
            notes.when(
              loading: () => const ScoutFeedback(),
              error: (error, _) => ScoutFeedback(
                  error: error,
                  settings: settings,
                  retry: () =>
                      ref.invalidate(scoutNotificationsProvider(instance))),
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
                return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (items.isEmpty)
                        const Card(child: ListTile(title: Text('暂无动态'))),
                      for (final entry in groups.entries) ...[
                        SectionTitle(entry.key),
                        for (final item in entry.value)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 9),
                              child: Card(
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
                              ))),
                      ],
                    ]);
              },
            ),
          ]),
    );
  }
}
