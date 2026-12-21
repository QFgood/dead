import 'package:dockdesk/core/widgets/dock_button.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/shell_motion.dart';
import '../../../core/widgets/spring_segmented_control.dart';
import '../../../core/theme/accent.dart';
import '../../../core/widgets/tactile_card.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../../modules/mediary_scout/mediary_scout_module.dart';
import 'stack_binding_dialog.dart';
import 'stack_bindings_page.dart';
import 'push_settings_page.dart';
import 'widgets/app_update_tile.dart';
import 'widgets/suite_update_tile.dart';

class HostSettingsTab extends ConsumerWidget {
  const HostSettingsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider).valueOrNull ?? ThemeMode.dark;
    final accent = ref.watch(accentProvider).valueOrNull ?? Accent.blue;
    final node = ref.watch(authProvider);
    final scoutApps = ref
        .watch(stacksProvider)
        .where((app) => app.matchedModuleId == const MediaryScoutModule().id)
        .toList();
    return ListView(padding: shellListPadding(context), children: [
      Text('设置', style: Theme.of(context).textTheme.headlineSmall),
      const SectionTitle('外观'),
      TactileCard(
          child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SpringSegmentedControl<ThemeMode>(
                        options: const {
                          ThemeMode.system: '跟随系统',
                          ThemeMode.light: '浅色',
                          ThemeMode.dark: '深色'
                        },
                        value: mode,
                        onChanged: ref.read(themeModeProvider.notifier).select),
                    const SizedBox(height: 16),
                    Text('主题强调色 · ${accent.label}',
                        style: Theme.of(context).textTheme.labelLarge),
                    Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          for (final choice in Accent.values)
                            Semantics(
                                selected: accent == choice,
                                child: DockIconButton(
                                  tooltip: choice.label,
                                  onPressed: () => ref
                                      .read(accentProvider.notifier)
                                      .select(choice),
                                  icon: CircleAvatar(
                                      radius: 16,
                                      backgroundColor: choice.seed,
                                      child: accent == choice
                                          ? Icon(Icons.check_rounded,
                                              size: 20,
                                              color: choice.seed
                                                          .computeLuminance() >
                                                      .18
                                                  ? Colors.black
                                                  : Colors.white)
                                          : null),
                                ))
                        ])
                  ]))),
      const SectionTitle('原生应用'),
      TactileCard(
        onTap: () => Navigator.of(context).push(CupertinoPageRoute<void>(
          builder: (_) => const StackBindingsPage(),
        )),
        child: const ListTile(
          leading: Icon(Icons.tune_rounded),
          title: Text('应用端口管理'),
          subtitle: Text('查看连接地址、覆盖端口或绑定原生面板'),
          trailing: ListEndBadge.chevron(),
        ),
      ),
      const SectionTitle('巡影 Scout'),
      if (scoutApps.isEmpty)
        const TactileCard(
          child: ListTile(
            leading: Icon(Icons.movie_outlined),
            title: Text('巡影服务端口'),
            subtitle: Text('请先在应用端口管理中绑定巡影服务。'),
          ),
        ),
      for (final app in scoutApps)
        TactileCard(
          key: ValueKey('scout-endpoint:${app.stackName}'),
          onTap: () =>
              editDockerBinding(context, ref, app, connectionOnly: true),
          child: ListTile(
            leading: const Icon(Icons.movie_outlined),
            title: Text(
                scoutApps.length == 1 ? '巡影服务端口' : '巡影服务端口 · ${app.stackName}'),
            subtitle: Text('${app.baseUrl ?? '未检测到端口'}\n${app.endpointSource}'),
            trailing: const ListEndBadge.chevron(),
          ),
        ),
      const SectionTitle('通知'),
      TactileCard(
        onTap: () => Navigator.of(context).push(CupertinoPageRoute<void>(
          builder: (_) => const PushSettingsPage(),
        )),
        child: const ListTile(
          leading: Icon(Icons.notifications_outlined),
          title: Text('通知与推送'),
          trailing: ListEndBadge.chevron(),
        ),
      ),
      const SectionTitle('关于与更新'),
      const AppUpdateTile(),
      const SizedBox(height: 12),
      const SuiteUpdateTile(),
      const SectionTitle('节点'),
      TactileCard(
          child: Column(children: [
        if (node != null)
          ListTile(
              leading: const Icon(Icons.dns_outlined),
              title: Text(node.label),
              subtitle: Text(node.address)),
        TactileCard(
            surface: false,
            child:
                const ListTile(leading: Icon(Icons.add), title: Text('添加节点')),
            onTap: () => context.push('/login')),
        TactileCard(
            surface: false,
            child: const ListTile(
                leading: Icon(Icons.logout), title: Text('退出登录')),
            onTap: () async {
              if (!await confirmAction(context, '退出登录', '结束当前节点的会话？',
                      destructive: true, action: '退出登录') ||
                  !context.mounted) {
                return;
              }
              final auth = ref.read(authProvider.notifier);
              context.go('/login');
              await auth.logout();
            }),
      ])),
    ]);
  }
}
