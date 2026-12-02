import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/module/bound_docker_app.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/pulsing_dot.dart';
import '../../../core/widgets/service_icon_resolver.dart';
import '../../../core/widgets/shell_motion.dart';
import '../../../core/widgets/tactile_card.dart';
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
    final apps = ref.watch(stacksProvider);
    final node = ref.watch(authProvider);
    final transport = ref.watch(transportProvider);
    final syncError = ref.watch(syncErrorProvider);
    if (node == null) return const SizedBox.shrink();

    final native = apps.where((app) => app.matchedModuleId != null).toList();
    final other = apps.where((app) => app.matchedModuleId == null).toList();
    final filtered =
        other.where((app) => _filter == null || app.status == _filter).toList();
    final running =
        apps.where((app) => app.status == DockerStackStatus.running).length;
    final stopped =
        apps.where((app) => app.status == DockerStackStatus.exited).length;
    final containers =
        apps.fold<int>(0, (count, app) => count + app.runningContainers);
    final padding = shellListPadding(context, top: 8);

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding:
              EdgeInsets.fromLTRB(padding.left, padding.top, padding.right, 0),
          sliver: SliverList.list(children: [
            StaggeredEntrance(
              index: 0,
              child: _HostHero(
                host: node.label,
                address: node.address,
                badge: node.isMock ? 'Mock 演示' : 'LAN 直连',
                transport: transport,
                syncError: syncError,
                containers: containers,
                metrics: [
                  ('运行中', running),
                  ('已停止', stopped),
                  ('原生应用', native.length)
                ],
              ),
            ),
            if (native.isNotEmpty) ...[
              const SectionTitle('已适配原生应用'),
              for (final (index, app) in native.indexed)
                Padding(
                  key: ValueKey(app.stackName),
                  padding: const EdgeInsets.only(bottom: 4),
                  child: StaggeredEntrance(
                    index: index + 1,
                    child: TactileCard(
                      onTap: () => _open(app),
                      onLongPress: () => editDockerBinding(context, ref, app),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 7),
                        leading: ServiceIcon(_style(app), size: 47),
                        title: Text(app.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                            '${app.status.label} · ${_endpoint(app)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                        trailing: const Icon(Icons.chevron_right_rounded),
                      ),
                    ),
                  ),
                ),
            ],
            SectionTitle(
              '其他 Docker 服务 (${other.length})',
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
                  const Icon(Icons.expand_more, size: 18),
                ]),
              ),
            ),
            if (filtered.isEmpty)
              const TactileCard(
                  child: ListTile(title: Text('没有匹配的 Docker 服务'))),
          ]),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
              padding.left, 0, padding.right, padding.bottom),
          sliver: SliverLayoutBuilder(builder: (context, constraints) {
            final width = constraints.crossAxisExtent;
            final columns = (width / 110).floor().clamp(2, 5);
            return SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                mainAxisExtent: 112,
              ),
              itemCount: filtered.length,
              itemBuilder: (context, index) {
                final app = filtered[index];
                final colors = AppColors.of(context);
                final active = app.status == DockerStackStatus.running;
                return StaggeredEntrance(
                  key: ValueKey(app.stackName),
                  index: index + 2,
                  child: TactileCard(
                    onTap: () => _open(app),
                    onLongPress: () => editDockerBinding(context, ref, app),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            ServiceIcon(_style(app), size: 43),
                            const SizedBox(height: 8),
                            Text(app.stackName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 3),
                            Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.circle,
                                      size: 5,
                                      color: active
                                          ? colors.statusRunning
                                          : colors.textSecondary),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      app.status == DockerStackStatus.exited
                                          ? '已停止'
                                          : _endpoint(app),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: colors.textSecondary,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures()
                                          ]),
                                    ),
                                  ),
                                ]),
                          ]),
                    ),
                  ),
                );
              },
            );
          }),
        ),
      ],
    );
  }

  ServiceIconStyle _style(BoundDockerApp app) =>
      ServiceIconResolver.resolve(app.stackName, module: app.matchedModuleId);

  String _endpoint(BoundDockerApp app) => app.port != null
      ? ':${app.port}'
      : app.customUrl != null
          ? '自定义地址'
          : '未检测到端口';

  void _open(BoundDockerApp app) =>
      context.push('/desktop/app/${Uri.encodeComponent(app.stackName)}');
}

class _HostHero extends StatelessWidget {
  const _HostHero({
    required this.host,
    required this.address,
    required this.badge,
    required this.transport,
    required this.syncError,
    required this.containers,
    required this.metrics,
  });

  final String host, address, badge, transport;
  final String? syncError;
  final int containers;
  final List<(String, int)> metrics;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = AppColors.of(context);
    final connected = syncError == null;
    final statusColor = connected
        ? (dark ? colors.statusRunning : const Color(0xFF087B57))
        : colors.statusError;
    return TactileCard(
      surface: false,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: dark ? const Color(0x14FFFFFF) : const Color(0xFFC9D9F1)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? const [Color(0xFF1A2336), Color(0xFF121722)]
                : const [Color(0xFFE8F0FF), Color(0xFFF8FAFF)],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              ServiceIcon(
                (
                  icon: Icons.dns_rounded,
                  start: const Color(0xFF285AD6),
                  end: const Color(0xFF6199FF)
                ),
                size: 35,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(host,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: transport.isEmpty ? badge : transport,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30),
                    color: (dark ? Colors.white : colors.primary)
                        .withValues(alpha: .08),
                    border: Border.all(
                        color: (dark ? Colors.white : colors.primary)
                            .withValues(alpha: .1)),
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    child: Text(badge,
                        maxLines: 1,
                        style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: .3,
                            color: dark
                                ? const Color(0xFFC1D6FF)
                                : colors.primary)),
                  ),
                ),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(left: 45, top: 1),
              child: Row(children: [
                Expanded(
                  child: Text(address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: colors.textSecondary,
                          fontSize: 12,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                ),
              ]),
            ),
            const SizedBox(height: 9),
            Row(children: [
              PulsingDot(color: statusColor, pulsing: connected),
              const SizedBox(width: 4),
              Expanded(
                child: Text(connected ? '已连接 · $containers 个运行中容器' : '同步失败',
                    style: TextStyle(
                        fontSize: 12,
                        color: statusColor,
                        fontWeight: FontWeight.w600)),
              ),
            ]),
            if (syncError != null)
              Text(syncError!, style: TextStyle(color: colors.textSecondary)),
            const SizedBox(height: 10),
            Row(children: [
              for (final (index, (label, value)) in metrics.indexed) ...[
                if (index > 0) const SizedBox(width: 7),
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: dark
                          ? const Color(0xFF101622)
                          : const Color(0xFFDDE8FA),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Column(children: [
                        Text('$value',
                            style: TextStyle(
                              color: colors.textPrimary,
                              height: 1.2,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                            )),
                        const SizedBox(height: 2),
                        Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: colors.textSecondary, fontSize: 10)),
                      ]),
                    ),
                  ),
                ),
              ],
            ]),
          ]),
        ),
      ),
    );
  }
}
