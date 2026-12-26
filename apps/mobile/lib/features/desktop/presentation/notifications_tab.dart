import 'package:dockdesk/core/widgets/dock_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/module/app_module_registry.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/shell_motion.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../generic_docker/presentation/in_app_webview_page.dart';
import '../data/host_notice_providers.dart';
import '../data/node_overview_client.dart';
import '../domain/host_notice.dart';
import 'stack_binding_dialog.dart';
import 'widgets/host_notice_card.dart';

class NotificationsTab extends ConsumerStatefulWidget {
  const NotificationsTab({super.key});

  @override
  ConsumerState<NotificationsTab> createState() => _NotificationsTabState();
}

class _NotificationsTabState extends ConsumerState<NotificationsTab> {
  String? _source;

  Future<void> _markRead(String nodeId, List<HostNotice> notes) async {
    if (notes.isEmpty) return;
    final client = ref.read(nodeOverviewProvider);
    try {
      await ref.read(hostNoticeStoreProvider).update(
          nodeId, (state) => state.markRead(notes.map((note) => note.id)));
      if (mounted) ref.invalidate(noticeDispositionProvider(nodeId));
    } catch (error) {
      if (mounted) showFailure(context, error);
      return;
    }
    try {
      await client
          ?.markRead(notes.map((note) => note.remoteId).nonNulls.toList());
    } catch (_) {
      if (mounted) showMessage(context, '已在本机标记为已读，服务器暂未同步。');
    }
  }

  Future<void> _delete(String nodeId, HostNotice notice) async {
    try {
      await ref
          .read(hostNoticeStoreProvider)
          .update(nodeId, (state) => state.delete(notice.id));
      if (mounted) ref.invalidate(noticeDispositionProvider(nodeId));
    } catch (error) {
      if (mounted) showFailure(context, error);
    }
  }

  void _open(String nodeId, HostNotice notice, bool unread) {
    final registry = ref.read(appModuleRegistryProvider);
    final candidates = ref.read(stacksProvider).where((app) {
      if (notice.source == 'uptime_kuma') {
        return (notice.stackName == null || notice.stackName == app.stackName) &&
            RegExp(r'uptime|kuma', caseSensitive: false).hasMatch(app.stackName);
      }
      if (registry.byId(app.matchedModuleId) == null) return false;
      if (notice.stackName != null) {
        return app.stackName == notice.stackName &&
            (notice.source == 'system' || notice.source == app.matchedModuleId);
      }
      return notice.source == app.matchedModuleId;
    }).toList();
    if (unread) _markRead(nodeId, [notice]);
    if (candidates.length != 1) return;
    final app = candidates.single;
    if (registry.byId(app.matchedModuleId) != null) {
      context.push('/desktop/app/${Uri.encodeComponent(app.stackName)}');
    } else if (app.baseUrl case final url?) {
      openWebPanel(context, app.displayName, url,
          mock: ref.read(authProvider)?.isMock == true);
    } else {
      editDockerBinding(context, ref, app);
    }
  }

  @override
  Widget build(BuildContext context) {
    final node = ref.watch(authProvider);
    if (node == null) return const SizedBox.shrink();
    final registry = ref.watch(appModuleRegistryProvider);
    final feed = ref.watch(hostNoticeFeedProvider);
    final local = ref.watch(noticeDispositionProvider(node.id));
    final state = local.valueOrNull;
    final notices = ref.watch(visibleHostNoticesProvider);
    final remaining = state == null
        ? const <HostNotice>[]
        : notices.where((note) => !state.deleted.contains(note.id)).toList();
    final unread = remaining.where((note) => state!.isUnread(note)).toList();
    final filtered =
        remaining.where((note) => _source == null || note.source == _source);
    final today = DateUtils.dateOnly(DateTime.now());
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final groups = <String, List<HostNotice>>{};
    for (final note in filtered) {
      final date = DateUtils.dateOnly(note.createdAt.toLocal());
      final group = !date.isBefore(today)
          ? '今天'
          : date == yesterday
              ? '昨天'
              : '更早';
      groups.putIfAbsent(group, () => []).add(note);
    }
    final padding = shellListPadding(context);
    final error = feed.asError?.error ?? local.asError?.error;

    return RefreshIndicator(
      onRefresh: () async {
        try {
          ref.invalidate(hostNoticeFeedProvider);
          await ref.read(hostNoticeFeedProvider.future);
        } catch (_) {
          // The provider exposes the failure in the tab.
        }
      },
      child: CustomScrollView(scrollCacheExtent: const ScrollCacheExtent.pixels(800), slivers: [
        SliverPadding(
          padding:
              EdgeInsets.fromLTRB(padding.left, padding.top, padding.right, 0),
          sliver: SliverList.list(children: [
            Row(children: [
              Expanded(
                  child: Text('通知',
                      style: Theme.of(context).textTheme.headlineSmall)),
              DockTextButton(
                onPressed:
                    unread.isEmpty ? null : () => _markRead(node.id, unread),
                icon: const Icon(Icons.done_all, size: 18),
                child: const Text('全部已读'),
              ),
            ]),
            const SizedBox(height: 7),
            Wrap(spacing: 8, children: [
              for (final (label, source) in const <(String, String?)>[
                ('全部', null),
                ('系统', 'system'),
                ('巡影', 'mediary_scout'),
                ('Uptime Kuma', 'uptime_kuma'),
              ])
                DockChip(
                  label: Text(label),
                  selected: _source == source,
                  onSelected: (_) => setState(() => _source = source),
                ),
            ]),
            if ((feed.isLoading || local.isLoading) && remaining.isEmpty)
              const Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: LinearProgressIndicator())
            else if (error != null || feed.valueOrNull?.partial == true)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.info_outline),
                title: Text(error != null ? '暂时无法加载通知' : '部分应用通知暂不可用'),
                trailing: DockTextButton(
                    onPressed: () {
                      ref.invalidate(hostNoticeFeedProvider);
                      ref.invalidate(noticeDispositionProvider(node.id));
                    },
                    child: const Text('重试')),
              )
            else if (groups.isEmpty)
              const ListTile(
                  contentPadding: EdgeInsets.zero, title: Text('暂无通知')),
          ]),
        ),
        for (final entry in groups.entries)
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: padding.left),
            sliver: SliverList.builder(
              addRepaintBoundaries: false,
              itemCount: entry.value.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) return SectionTitle(entry.key);
                final notice = entry.value[index - 1];
                final isUnread = state!.isUnread(notice);
                return Padding(
                  key: ValueKey(notice.id),
                  padding: const EdgeInsets.only(bottom: 12),
                  child: RepaintBoundary(
                    child: HostNoticeCard(
                      notice: notice,
                      sourceLabel: notice.sourceName ??
                          switch (notice.source) {
                            'uptime_kuma' => 'Uptime Kuma',
                            'system' => '系统',
                            _ => registry.byId(notice.source)?.displayName ??
                                notice.source,
                          },
                      unread: isUnread,
                      onOpen: () => _open(node.id, notice, isUnread),
                      onRead: () =>
                          _markRead(node.id, isUnread ? [notice] : const []),
                      onDelete: () => _delete(node.id, notice),
                    ),
                  ),
                );
              },
            ),
          ),
        SliverToBoxAdapter(child: SizedBox(height: padding.bottom)),
      ]),
    );
  }
}
