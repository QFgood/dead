import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/shell_motion.dart';
import '../../../core/widgets/tactile_card.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/presentation/auth_controller.dart';
import 'stack_bindings_page.dart';
import 'push_settings_page.dart';
import 'widgets/app_update_tile.dart';

class HostSettingsTab extends ConsumerWidget {
  const HostSettingsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider).valueOrNull ?? ThemeMode.system;
    final node = ref.watch(authProvider);
    return ListView(padding: shellListPadding(context), children: [
      Text('设置', style: Theme.of(context).textTheme.headlineSmall),
      const SectionTitle('外观'),
      TactileCard(
          glass: true,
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
        glass: true,
        onTap: () => Navigator.of(context).push(CupertinoPageRoute<void>(
          builder: (_) => const StackBindingsPage(),
        )),
        child: const ListTile(
          leading: Icon(Icons.tune_rounded),
          title: Text('应用端口管理'),
          subtitle: Text('查看连接地址、覆盖端口或绑定原生面板'),
          trailing: Icon(Icons.chevron_right_rounded),
        ),
      ),
      const SectionTitle('通知'),
      TactileCard(
        glass: true,
        onTap: () => Navigator.of(context).push(CupertinoPageRoute<void>(
          builder: (_) => const PushSettingsPage(),
        )),
        child: const ListTile(
          leading: Icon(Icons.notifications_outlined),
          title: Text('通知与推送'),
          trailing: Icon(Icons.chevron_right_rounded),
        ),
      ),
      const SectionTitle('关于'),
      const AppUpdateTile(),
      const SectionTitle('节点'),
      TactileCard(
          glass: true,
          child: Column(children: [
            if (node != null)
              ListTile(
                  leading: const Icon(Icons.dns_outlined),
                  title: Text(node.label),
                  subtitle: Text(node.address)),
            TactileCard(
                surface: false,
                child: const ListTile(
                    leading: Icon(Icons.add), title: Text('添加节点')),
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
