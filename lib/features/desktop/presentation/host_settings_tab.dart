import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/shell_motion.dart';
import '../../../core/widgets/tactile_card.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../../modules/mediary_scout/mediary_scout_module.dart';
import '../../../modules/music_scout/music_scout_module.dart';
import 'stack_binding_dialog.dart';
import 'stack_bindings_page.dart';
import 'push_settings_page.dart';
import 'widgets/app_update_tile.dart';

class HostSettingsTab extends ConsumerWidget {
  const HostSettingsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider).valueOrNull ?? ThemeMode.dark;
    final node = ref.watch(authProvider);
    final stacks = ref.watch(stacksProvider);
    final scoutApps = stacks
        .where((app) => app.matchedModuleId == const MediaryScoutModule().id)
        .toList();
    final musicApps = stacks
        .where((app) => app.matchedModuleId == const MusicScoutModule().id)
        .toList();
    return ListView(padding: shellListPadding(context), children: [
      Text('设置', style: Theme.of(context).textTheme.headlineSmall),
      const SectionTitle('外观'),
      TactileCard(
          child: Padding(
              padding: const EdgeInsets.all(14),
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                segments: const [
                  ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('跟随系统',
                          maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ButtonSegment(value: ThemeMode.light, label: Text('浅色')),
                  ButtonSegment(value: ThemeMode.dark, label: Text('深色')),
                ],
                selected: {mode},
                onSelectionChanged: (values) =>
                    ref.read(themeModeProvider.notifier).select(values.single),
              ))),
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
      const SectionTitle('巡音 Music'),
      if (musicApps.isEmpty)
        const TactileCard(
            child: ListTile(
                leading: Icon(Icons.music_note_outlined),
                title: Text('巡音服务端口'),
                subtitle: Text('默认 3007 · 请先部署或绑定巡音服务。'))),
      for (final app in musicApps)
        TactileCard(
          key: ValueKey('music-endpoint:${app.stackName}'),
          onTap: () =>
              editDockerBinding(context, ref, app, connectionOnly: true),
          child: ListTile(
            leading: const Icon(Icons.music_note_outlined),
            title: Text(
                musicApps.length == 1 ? '巡音服务端口' : '巡音服务端口 · ${app.stackName}'),
            subtitle:
                Text('${app.baseUrl ?? '默认端口 3007'}\n${app.endpointSource}'),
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
                      action: '退出登录') ||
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
