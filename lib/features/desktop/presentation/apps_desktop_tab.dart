import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/module/app_module_registry.dart';
import '../../../core/module/bound_docker_app.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../generic_docker/presentation/generic_docker_page.dart';

class AppsDesktopTab extends ConsumerStatefulWidget {
  const AppsDesktopTab({super.key});
  @override
  ConsumerState<AppsDesktopTab> createState() => _AppsDesktopTabState();
}

class _AppsDesktopTabState extends ConsumerState<AppsDesktopTab> {
  DockerStackStatus? _filter;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final apps = ref.watch(stacksProvider);
    final node = ref.watch(authProvider)!;
    final transport = ref.watch(transportProvider);
    final syncError = ref.watch(syncErrorProvider);
    final registry = ref.watch(appModuleRegistryProvider);
    final native = apps.where((app) => app.matchedModuleId != null);
    final filtered =
        apps.where((app) => _filter == null || app.status == _filter);
    final running =
        apps.where((app) => app.status == DockerStackStatus.running).length;
    final stopped =
        apps.where((app) => app.status == DockerStackStatus.exited).length;
    final containers =
        apps.fold<int>(0, (count, app) => count + app.runningContainers);

    return ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
        children: [
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        AppGlyph(Icons.dns_outlined, colors.primary),
                        const SizedBox(width: 12),
                        Expanded(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(node.label,
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              Text(node.address,
                                  style:
                                      TextStyle(color: colors.textSecondary)),
                            ])),
                        Flexible(
                            child: Text(
                                node.isMock ? 'Mock 演示' : 'Dockge · $transport',
                                textAlign: TextAlign.end,
                                style: TextStyle(color: colors.primary))),
                      ]),
                      const SizedBox(height: 12),
                      Text(
                        syncError == null
                            ? '● 已连接 · $containers 个运行中容器'
                            : '● 同步失败',
                        style: TextStyle(
                          color: syncError == null
                              ? colors.statusRunning
                              : colors.statusError,
                        ),
                      ),
                      if (syncError != null)
                        Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(syncError)),
                      const Divider(height: 26),
                      Row(children: [
                        _Metric(label: '运行中', value: running),
                        _Metric(label: '已停止', value: stopped),
                        _Metric(label: '原生应用', value: native.length),
                      ]),
                    ],
                  ))),
          if (native.isNotEmpty) ...[
            const SectionTitle('已适配原生应用'),
            for (final app in native)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Card(
                    child: ListTile(
                  contentPadding: const EdgeInsets.all(14),
                  leading: AppGlyph(registry.byId(app.matchedModuleId)!.icon,
                      registry.byId(app.matchedModuleId)!.brandColor,
                      size: 52),
                  title: Text(app.displayName),
                  subtitle: Text('${app.status.label} · ${_endpoint(app)}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _open(context, app),
                  onLongPress: () => editDockerBinding(context, ref, app),
                )),
              ),
          ],
          SectionTitle(
            '全部 Docker 服务 (${apps.length})',
            trailing: PopupMenuButton<String>(
              tooltip: '筛选',
              onSelected: (filter) => setState(() => _filter =
                  filter == 'all' ? null : DockerStackStatus.parse(filter)),
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'all', child: Text('全部')),
                PopupMenuItem(value: 'running', child: Text('运行中')),
                PopupMenuItem(value: 'exited', child: Text('已停止')),
              ],
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(_filter?.label ?? '筛选'),
                const Icon(Icons.expand_more),
              ]),
            ),
          ),
          if (filtered.isEmpty)
            const Card(child: ListTile(title: Text('没有匹配的 Docker 服务'))),
          LayoutBuilder(builder: (context, constraints) {
            final count = constraints.maxWidth < 290 ? 2 : 3;
            return GridView.count(
              crossAxisCount: count,
              shrinkWrap: true,
              primary: false,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio:
                  (constraints.maxWidth - 12 * (count - 1)) / count / 128,
              children: [
                for (final app in filtered)
                  Card(
                      child: InkWell(
                    onTap: () => _open(context, app),
                    onLongPress: () => editDockerBinding(context, ref, app),
                    child: Padding(
                        padding: const EdgeInsets.all(7),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AppGlyph(
                                registry.byId(app.matchedModuleId)?.icon ??
                                    Icons.widgets_outlined,
                                registry
                                        .byId(app.matchedModuleId)
                                        ?.brandColor ??
                                    colors.primary),
                            const SizedBox(height: 8),
                            Text(app.stackName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall),
                            const SizedBox(height: 4),
                            Flexible(
                                child: Text(
                              app.status == DockerStackStatus.exited
                                  ? '已停止'
                                  : '● ${_endpoint(app)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 12,
                                  color: app.status == DockerStackStatus.running
                                      ? colors.statusRunning
                                      : colors.textSecondary),
                            )),
                          ],
                        )),
                  )),
              ],
            );
          }),
        ]);
  }

  String _endpoint(BoundDockerApp app) => app.port != null
      ? ':${app.port}'
      : app.customUrl != null
          ? '自定义地址'
          : '未检测到端口';

  void _open(BuildContext context, BoundDockerApp app) =>
      context.push('/desktop/app/${Uri.encodeComponent(app.stackName)}');
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Expanded(
          child: Column(children: [
        Text('$value', style: Theme.of(context).textTheme.titleLarge),
        Text(label,
            style: TextStyle(color: AppColors.of(context).textSecondary)),
      ]));
}
