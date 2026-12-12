import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/oled_navigation_bar.dart';
import '../../../core/widgets/shell_motion.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/domain/server_node.dart';
import '../../auth/presentation/auth_controller.dart';
import 'apps_desktop_tab.dart';
import 'host_settings_tab.dart';
import '../data/host_notice_providers.dart';
import 'notifications_tab.dart';
import 'widgets/ntfy_app_bridge.dart';

class DesktopShellPage extends ConsumerStatefulWidget {
  const DesktopShellPage({super.key});
  @override
  ConsumerState<DesktopShellPage> createState() => _DesktopShellPageState();
}

class _DesktopShellPageState extends ConsumerState<DesktopShellPage> {
  bool _switching = false;

  Future<void> _chooseNode(ServerNode current) async {
    final nodes =
        ref.read(recentNodesProvider).valueOrNull ?? const <ServerNode>[];
    final node = await showModalBottomSheet<ServerNode>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              for (final node in [...nodes, ServerNode.demo])
                ListTile(
                  leading: Icon(node.id == current.id
                      ? Icons.check_circle
                      : Icons.dns_outlined),
                  title: Text(node.label),
                  subtitle: Text(node.address),
                  onTap: () => Navigator.pop(context, node),
                ),
            ])));
    if (!mounted || node == null || node.id == current.id) return;
    setState(() => _switching = true);
    try {
      await ref.read(authProvider.notifier).connect(node);
    } catch (error) {
      if (mounted) showFailure(context, error);
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  Future<void> _refresh() async {
    try {
      await ref.read(authProvider.notifier).sync();
      if (mounted) ref.invalidate(hostNoticeFeedProvider);
    } catch (error) {
      if (mounted) showFailure(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final node = ref.watch(authProvider);
    final tab = ref.watch(desktopTabProvider);
    final busy = ref.watch(syncBusyProvider) || _switching;
    if (node == null) return const SizedBox.shrink();
    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        title: TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.onSurface,
          ),
          onPressed: busy ? null : () => _chooseNode(node),
          icon: const Icon(Icons.dns_outlined),
          label: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
                child: Text(node.address,
                    maxLines: 1, overflow: TextOverflow.ellipsis)),
            const Icon(Icons.expand_more, size: 18),
          ]),
        ),
        actions: [
          AppBarAction(
              tooltip: '刷新同步',
              onPressed: busy ? null : _refresh,
              icon: const Icon(Icons.refresh)),
          const SizedBox(width: 8),
          AppBarAction(
              tooltip: '添加节点',
              onPressed: busy ? null : () => context.push('/login'),
              icon: const Icon(Icons.add)),
        ],
      ),
      body: Column(children: [
        if (busy) const LinearProgressIndicator(),
        Expanded(
            child: FadeIndexedStack(index: tab, children: [
          AppsDesktopTab(visible: tab == 0),
          NotificationsTab(key: ValueKey(node.id)),
          const HostSettingsTab(),
        ])),
      ]),
      bottomNavigationBar: Consumer(builder: (context, ref, _) {
        final unread = ref.watch(hasUnreadHostNoticesProvider);
        return OledNavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (index) {
            ref.read(desktopTabProvider.notifier).state = index;
            if (index == 1) ref.invalidate(hostNoticeFeedProvider);
          },
          destinations: [
            const NavigationDestination(
                icon: Icon(Icons.grid_view_outlined),
                selectedIcon: Icon(Icons.grid_view_rounded),
                label: '桌面'),
            NavigationDestination(
                icon: Badge(
                  key: const ValueKey('host-notice-badge'),
                  isLabelVisible: unread,
                  child: const Icon(Icons.notifications_none_rounded),
                ),
                selectedIcon: Badge(
                  isLabelVisible: unread,
                  child: const Icon(Icons.notifications_rounded),
                ),
                tooltip: unread ? '通知，有未读消息' : '通知',
                label: '通知'),
            const NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: '设置'),
          ],
        );
      }),
    );
  }
}
