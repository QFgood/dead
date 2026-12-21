import 'package:dockdesk/core/widgets/dock_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/module/app_module_registry.dart';
import '../../../core/widgets/service_icon_resolver.dart';
import '../../../core/widgets/shell_motion.dart';
import '../../../core/widgets/tactile_card.dart';
import '../../auth/presentation/auth_controller.dart';
import 'stack_binding_dialog.dart';

class StackBindingsPage extends ConsumerStatefulWidget {
  const StackBindingsPage({super.key});

  @override
  ConsumerState<StackBindingsPage> createState() => _StackBindingsPageState();
}

class _StackBindingsPageState extends ConsumerState<StackBindingsPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final registry = ref.watch(appModuleRegistryProvider);
    final apps = ref
        .watch(stacksProvider)
        .where((app) => app.stackName.toLowerCase().contains(_query))
        .toList();
    return Scaffold(
      appBar: AppBar(leading: dockBackAction(context), title: const Text('应用端口管理')),
      body: CustomScrollView(scrollCacheExtent: const ScrollCacheExtent.pixels(400), slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          sliver: SliverToBoxAdapter(
              child: TextField(
            onChanged: (value) =>
                setState(() => _query = value.trim().toLowerCase()),
            decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search), labelText: '查找 Stack'),
          )),
        ),
        if (apps.isEmpty)
          const SliverToBoxAdapter(child: ListTile(title: Text('没有匹配的 Stack'))),
        SliverPadding(
          padding: shellListPadding(context, top: 0),
          sliver: SliverList.builder(
            addRepaintBoundaries: false,
            itemCount: apps.length,
            itemBuilder: (context, index) {
              final app = apps[index];
              final description =
                  registry.byId(app.matchedModuleId)?.displayName ?? '未绑定原生面板';
              return Padding(
                key: ValueKey(app.stackName),
                padding: const EdgeInsets.only(bottom: 9),
                child: RepaintBoundary(
                  child: TactileCard(
                    onTap: () => editDockerBinding(context, ref, app),
                    child: ListTile(
                      leading: ServiceIcon(
                          ServiceIconResolver.resolve(app.stackName,
                              module: app.matchedModuleId),
                          size: 38),
                      title: Text(app.stackName,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('$description · ${app.endpointSource}\n'
                          '${app.baseUrl ?? '未检测到端口，请手动设置'}'),
                      isThreeLine: true,
                      trailing: const Icon(Icons.edit_outlined, size: 18),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}
