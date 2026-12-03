import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/module/app_module_registry.dart';
import '../../../core/module/bound_docker_app.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/presentation/auth_controller.dart';

Future<void> editDockerBinding(
    BuildContext context, WidgetRef ref, BoundDockerApp app) async {
  final node = ref.read(authProvider);
  final auth = ref.read(authProvider.notifier);
  final registry = ref.read(appModuleRegistryProvider);
  final saved = await auth.bindingFor(app);
  if (!context.mounted) return;
  final result = await showDialog<(String, int?, String?)>(
      context: context,
      builder: (context) =>
          _BindingDialog(saved: saved, app: app, registry: registry));
  if (result == null ||
      !context.mounted ||
      ref.read(authProvider)?.id != node?.id) {
    return;
  }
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
  late String _module = _initialModule();

  String _initialModule() {
    final saved = jsonString(widget.saved['module'], 'auto');
    return saved == 'generic' || widget.registry.byId(saved) != null
        ? saved
        : 'auto';
  }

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
                        value: 'generic', child: Text('不显示在桌面')),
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
