import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/module/app_module_registry.dart';
import '../../../core/module/bound_docker_app.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/service_icon_resolver.dart';
import '../../../core/widgets/shell_motion.dart';
import '../../../core/widgets/tactile_card.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/host_notice_providers.dart';
import '../data/node_overview_client.dart';
import 'widgets/host_system_card.dart';

class AppsDesktopTab extends ConsumerWidget {
  const AppsDesktopTab({super.key, required this.visible});
  final bool visible;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final node = ref.watch(authProvider);
    if (node == null) return const SizedBox.shrink();
    final registry = ref.watch(appModuleRegistryProvider);
    final apps = ref
        .watch(stacksProvider)
        .where((app) => registry.byId(app.matchedModuleId) != null)
        .toList();
    final overview = ref.watch(nodeOverviewProvider);
    final transport = ref.watch(transportProvider);
    final syncError = ref.watch(syncErrorProvider);
    final padding = shellListPadding(context, top: 8);
    final colors = AppColors.of(context);

    return CustomScrollView(
      cacheExtent: 400,
      slivers: [
        SliverPadding(
          padding:
              EdgeInsets.fromLTRB(padding.left, padding.top, padding.right, 0),
          sliver: SliverList.list(children: [
            StaggeredEntrance(
              index: 0,
              child: HostSystemCard(
                  key: ValueKey(node.id),
                  node: node,
                  client: overview,
                  visible: visible,
                  transport: transport,
                  syncError: syncError),
            ),
            const SectionTitle('已适配原生应用'),
            if (apps.isEmpty)
              const TactileCard(
                  child: ListTile(
                leading: Icon(Icons.apps_outlined),
                title: Text('暂无已绑定的原生应用'),
                subtitle: Text('可在设置中管理 Stack 与原生面板的绑定。'),
              )),
            if (apps.length <= 2)
              for (final (index, app) in apps.indexed)
                Padding(
                  key: ValueKey(app.stackName),
                  padding: const EdgeInsets.only(bottom: 12),
                  child: StaggeredEntrance(
                    index: index + 1,
                    child: TactileCard(
                      onTap: () => _open(context, ref, app),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        leading: ServiceIcon(
                            ServiceIconResolver.resolve(app.stackName,
                                module: app.matchedModuleId),
                            size: 52),
                        title: Text(app.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text('${app.stackName} · ${_endpoint(app)}',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: colors.textSecondary)),
                        trailing: const ListEndBadge.chevron(),
                      ),
                    ),
                  ),
                ),
          ]),
        ),
        if (apps.length >= 3)
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: padding.left),
            sliver: SliverLayoutBuilder(builder: (context, constraints) {
              final width = constraints.crossAxisExtent;
              return SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: width >= 360 ? 3 : 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  mainAxisExtent: 144,
                ),
                itemCount: apps.length,
                itemBuilder: (context, index) {
                  final app = apps[index];
                  return StaggeredEntrance(
                    key: ValueKey(app.stackName),
                    index: index + 1,
                    child: TactileCard(
                      onTap: () => _open(context, ref, app),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 7),
                        child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              ServiceIcon(
                                  ServiceIconResolver.resolve(app.stackName,
                                      module: app.matchedModuleId),
                                  size: 43),
                              const SizedBox(height: 8),
                              Text(app.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 3),
                              Text('${app.stackName} · ${_endpoint(app)}',
                                  textAlign: TextAlign.center,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: colors.textSecondary,
                                      fontSize: 11)),
                            ]),
                      ),
                    ),
                  );
                },
              );
            }),
          ),
        SliverToBoxAdapter(child: SizedBox(height: padding.bottom)),
      ],
    );
  }

  String _endpoint(BoundDockerApp app) => app.port != null
      ? ':${app.port}'
      : app.customUrl != null
          ? '自定义地址'
          : '未配置端口';

  Future<void> _open(
      BuildContext context, WidgetRef ref, BoundDockerApp app) async {
    await context.push('/desktop/app/${Uri.encodeComponent(app.stackName)}');
    if (context.mounted) ref.invalidate(hostNoticeFeedProvider);
  }
}
