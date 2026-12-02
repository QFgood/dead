import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/module/app_module_registry.dart';
import '../../../core/module/bound_docker_app.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../desktop/presentation/stacks_manage_tab.dart';
import 'in_app_webview_page.dart';

class GenericDockerPage extends ConsumerWidget {
  const GenericDockerPage({super.key, required this.app});
  final BoundDockerApp app;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mock = ref.watch(authProvider)?.isMock ?? false;
    final available = app.port != null || app.customUrl != null;
    return Scaffold(
      appBar: AppBar(
          title: Text(app.displayName), actions: [StackActionMenu(app: app)]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppGlyph(
                        Icons.widgets_outlined, AppColors.of(context).primary),
                    const SizedBox(height: 12),
                    Text(app.stackName,
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    StatusLabel(app.status),
                    const SizedBox(height: 8),
                    Text('${app.runningContainers} 个运行中容器'),
                    const Divider(height: 26),
                    SelectableText(available ? app.baseUrl : '未检测到端口'),
                    TextButton.icon(
                        onPressed: () => editDockerBinding(context, ref, app),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('编辑访问地址')),
                  ],
                ))),
        const SizedBox(height: 12),
        FilledButton.icon(
            onPressed: available
                ? () => openWebPanel(context, app.displayName, app.baseUrl,
                    mock: mock)
                : null,
            icon: const Icon(Icons.web),
            label: const Text('应用内打开 Web 面板')),
        if (app.urls.isNotEmpty) ...[
          const SectionTitle('访问地址'),
          for (final url in app.urls)
            ListTile(
                title: Text(url),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    openWebPanel(context, app.displayName, url, mock: mock)),
        ],
      ]),
    );
  }
}

Future<void> editDockerBinding(
    BuildContext context, WidgetRef ref, BoundDockerApp app) async {
  final auth = ref.read(authProvider.notifier);
  final registry = ref.read(appModuleRegistryProvider);
  final saved = await auth.bindingFor(app);
  if (!context.mounted) return;
  final result = await showDialog<(String, int?, String?)>(
      context: context,
      builder: (context) =>
          _BindingDialog(saved: saved, app: app, registry: registry));
  if (result == null || !context.mounted) return;
  try {
    await auth.saveBinding(app,
        module: result.$1, port: result.$2, url: result.$3);
    if (context.mounted) showMessage(context, '已保存应用绑定');
  } catch (error) {
    if (context.mounted) showFailure(context, error);
  }
}

class _BindingDialog extends StatefulWidget {
  const _BindingDialog(
      {required this.saved, required this.app, required this.registry});
  final Json saved;
  final BoundDockerApp app;
  final AppModuleRegistry registry;
  @override
  State<_BindingDialog> createState() => _BindingDialogState();
}

class _BindingDialogState extends State<_BindingDialog> {
  final _form = GlobalKey<FormState>();
  late final _port =
      TextEditingController(text: widget.saved['port']?.toString() ?? '');
  late final _url =
      TextEditingController(text: jsonString(widget.saved['url']));
  late String _module = jsonString(widget.saved['module'], 'auto');

  @override
  void dispose() {
    _port.dispose();
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('绑定原生面板'),
        content: Form(
            key: _form,
            child: SingleChildScrollView(
                child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: _module,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: '应用面板'),
                  items: [
                    const DropdownMenuItem(value: 'auto', child: Text('自动识别')),
                    const DropdownMenuItem(
                        value: 'generic', child: Text('通用面板')),
                    for (final module in widget.registry.modules)
                      DropdownMenuItem(
                          value: module.id, child: Text(module.displayName)),
                  ],
                  onChanged: (value) => setState(() {
                    _module = value!;
                    if (value == 'mediary_scout' &&
                        _port.text.isEmpty &&
                        widget.app.port == null) {
                      _port.text = '3000';
                    }
                  }),
                ),
                const SizedBox(height: 12),
                TextFormField(
                    controller: _port,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                        labelText: '覆盖端口',
                        hintText: widget.app.port?.toString()),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) return null;
                      final port = int.tryParse(value.trim());
                      return port != null && port > 0 && port <= 65535
                          ? null
                          : '请输入有效端口';
                    }),
                const SizedBox(height: 12),
                TextFormField(
                    controller: _url,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(labelText: '覆盖 URL'),
                    validator: (value) => value == null ||
                            value.trim().isEmpty ||
                            webUri(value) != null
                        ? null
                        : '请输入有效的 HTTP(S) 地址'),
              ],
            ))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(
              onPressed: () {
                if (_form.currentState!.validate()) {
                  Navigator.pop(context, (
                    _module,
                    int.tryParse(_port.text.trim()),
                    webUri(_url.text)?.toString()
                  ));
                }
              },
              child: const Text('保存')),
        ],
      );
}
