import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/shell_motion.dart';
import '../../../core/widgets/service_icon_resolver.dart';
import '../../../core/widgets/tactile_card.dart';
import '../../../core/module/bound_docker_app.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/data/dockge_client.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../generic_docker/presentation/in_app_webview_page.dart';

class StacksManageTab extends ConsumerWidget {
  const StacksManageTab({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stacks = ref.watch(stacksProvider);
    final mock = ref.watch(authProvider)?.isMock ?? false;
    return ListView(padding: shellListPadding(context), children: [
      Text('容器运维', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 12),
      if (stacks.isEmpty)
        const TactileCard(child: ListTile(title: Text('暂无 Stack'))),
      for (final (index, app) in stacks.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: StaggeredEntrance(
            key: ValueKey(app.stackName),
            index: index,
            child: TactileCard(
              onTap: () => context
                  .push('/desktop/app/${Uri.encodeComponent(app.stackName)}'),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      ServiceIcon(
                          ServiceIconResolver.resolve(app.stackName,
                              module: app.matchedModuleId),
                          size: 35),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(app.stackName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium)),
                      StackActionMenu(app: app),
                    ]),
                    StatusLabel(app.status),
                    const SizedBox(height: 5),
                    Text('${app.runningContainers} 个运行中容器'),
                    if (app.ports.isNotEmpty || app.port != null)
                      Wrap(spacing: 6, children: [
                        for (final port in {
                          ...app.ports,
                          if (app.port != null) app.port!
                        })
                          ActionChip(
                              label: Text(':$port'),
                              onPressed: () =>
                                  _portMenu(context, app, port, mock)),
                      ]),
                  ],
                ),
              ),
            ),
          ),
        ),
    ]);
  }

  Future<void> _portMenu(
      BuildContext context, BoundDockerApp app, int port, bool mock) async {
    final url = app.urls
            .where((value) => Uri.tryParse(value)?.port == port)
            .firstOrNull ??
        Uri(scheme: app.scheme, host: app.host, port: port).toString();
    final copy = await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                  leading: const Icon(Icons.copy),
                  title: const Text('复制地址'),
                  subtitle: Text(url),
                  onTap: () => Navigator.pop(context, true)),
              ListTile(
                  leading: const Icon(Icons.open_in_new),
                  title: const Text('打开地址'),
                  onTap: () => Navigator.pop(context, false)),
            ])));
    if (copy == null || !context.mounted) return;
    if (copy) {
      await Clipboard.setData(ClipboardData(text: url));
      if (context.mounted) showMessage(context, '已复制地址');
    } else {
      openWebPanel(context, app.stackName, url, mock: mock);
    }
  }
}

class StackActionMenu extends ConsumerWidget {
  const StackActionMenu({super.key, required this.app});
  final BoundDockerApp app;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      PopupMenuButton<StackAction>(
        tooltip: '容器操作',
        enabled:
            ref.watch(actionSupportProvider) && !ref.watch(syncBusyProvider),
        itemBuilder: (context) => [
          for (final action in StackAction.values)
            PopupMenuItem(
                value: action,
                enabled: switch (action) {
                  StackAction.start => app.status != DockerStackStatus.running,
                  StackAction.stop ||
                  StackAction.restart =>
                    app.status == DockerStackStatus.running,
                },
                child: Text(action.label)),
        ],
        onSelected: (action) async {
          if (!await confirmAction(context, '${action.label}容器',
                  '${action.label} ${app.stackName}？',
                  action: action.label) ||
              !context.mounted) {
            return;
          }
          try {
            await ref
                .read(authProvider.notifier)
                .sync(stack: app.stackName, action: action);
            if (context.mounted) showMessage(context, '${action.label}成功');
          } catch (error) {
            if (context.mounted) showFailure(context, error);
          }
        },
      );
}
