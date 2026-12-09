import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/module/app_module_registry.dart';
import '../../../core/module/bound_docker_app.dart';
import '../../../core/network/dio_factory.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../auth/presentation/auth_controller.dart';

Future<void> editDockerBinding(
    BuildContext context, WidgetRef ref, BoundDockerApp app,
    {bool connectionOnly = false}) async {
  final node = ref.read(authProvider);
  final auth = ref.read(authProvider.notifier);
  final registry = ref.read(appModuleRegistryProvider);
  final saved = await auth.bindingFor(app);
  if (!context.mounted) return;
  final result = await showDialog<(String, int?, String?)>(
      context: context,
      builder: (_) => _BindingDialog(
          saved: saved,
          app: app,
          registry: registry,
          connectionOnly: connectionOnly));
  if (result == null ||
      !context.mounted ||
      ref.read(authProvider)?.id != node?.id) {
    return;
  }

  BoundDockerApp? updated;
  try {
    updated = await auth.saveBinding(app,
        module: result.$1, port: result.$2, url: result.$3);
  } catch (error) {
    if (context.mounted) showFailure(context, error);
    return;
  }
  if (!context.mounted || updated == null) return;
  final address = updated.baseUrl;
  if (address == null) {
    showMessage(context, '已保存。未检测到端口，请手动填写端口或 URL。');
    return;
  }
  if (node?.isMock == true) {
    showMessage(context, '演示连接成功（$address）');
    return;
  }

  final dio = DioFactory.create(address);
  try {
    final response = await dio.get<dynamic>('/api/health');
    final status = response.statusCode ?? 0;
    final health = jsonMap(response.data);
    if (status < 200 || status >= 300) {
      throw NetworkException(status == 401 ? '身份验证失败' : '健康检查失败',
          status: status);
    }
    if (health['status'] != 'ok' && health['ok'] != true) {
      throw const NetworkException('健康检查未返回有效状态');
    }
    if (context.mounted) showMessage(context, '连接成功（$address）');
  } catch (error) {
    if (context.mounted) {
      showMessage(context,
          '地址已保存，连接测试失败（$address）：${NetworkException.describeRequest(error)}');
    }
  } finally {
    dio.close(force: true);
  }
}

class _BindingDialog extends StatefulWidget {
  const _BindingDialog({
    required this.saved,
    required this.app,
    required this.registry,
    required this.connectionOnly,
  });
  final Json saved;
  final BoundDockerApp app;
  final AppModuleRegistry registry;
  final bool connectionOnly;

  @override
  State<_BindingDialog> createState() => _BindingDialogState();
}

class _BindingDialogState extends State<_BindingDialog> {
  final _form = GlobalKey<FormState>();
  late final _endpoint = TextEditingController(
      text: jsonString(
          widget.saved['url'], widget.saved['port']?.toString() ?? ''));
  late String _module = _initialModule();

  String _initialModule() {
    final saved = jsonString(widget.saved['module'], 'auto');
    return saved == 'generic' || widget.registry.byId(saved) != null
        ? saved
        : 'auto';
  }

  Uri? _url(String value) {
    final url = webUri(value);
    return url != null && url.port > 0 && url.port <= 65535 ? url : null;
  }

  @override
  void dispose() {
    _endpoint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.connectionOnly
            ? widget.app.matchedModuleId == 'music_scout'
                ? '巡音服务端口'
                : '巡影服务端口'
            : '应用端口管理'),
        content: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.app.baseUrl ?? '未检测到端口，请手动设置'),
                Text(widget.app.endpointSource),
                if (!widget.connectionOnly) ...[
                  const SizedBox(height: 12),
                  const Text('Dockge 同步端口'),
                  if (widget.app.ports.isEmpty) const Text('未同步到映射端口'),
                  for (final port in widget.app.ports)
                    Text('${port.service.isEmpty ? '未知服务' : port.service} · '
                        '${port.hostPort} → ${port.containerPort ?? '—'}/${port.protocol}'
                        '${port.url == null ? '' : '\n${port.url}'}'),
                ],
                const SizedBox(height: 12),
                if (!widget.connectionOnly) ...[
                  DropdownButtonFormField<String>(
                    value: _module,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '应用面板'),
                    items: [
                      const DropdownMenuItem(
                          value: 'auto', child: Text('自动识别')),
                      const DropdownMenuItem(
                          value: 'generic', child: Text('不显示在桌面')),
                      for (final module in widget.registry.modules)
                        DropdownMenuItem(
                            value: module.id, child: Text(module.displayName)),
                    ],
                    onChanged: (value) => setState(() => _module = value!),
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _endpoint,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                      labelText: '端口号或完整 URL',
                      hintText: widget.app.matchedModuleId == 'music_scout'
                          ? '3007 或 http://NAS:3007'
                          : '18080 或 http://NAS:18080'),
                  validator: (value) {
                    final input = value?.trim() ?? '';
                    if (input.isEmpty) return null;
                    final port = int.tryParse(input);
                    if (port != null && port > 0 && port <= 65535 ||
                        _url(input) != null) {
                      return null;
                    }
                    return '请输入 1–65535 的端口或 HTTP(S) 地址';
                  },
                ),
                if (widget.app.hasManualEndpoint)
                  TextButton(
                      onPressed: () =>
                          Navigator.pop(context, (_module, null, null)),
                      child: Text(
                          widget.connectionOnly ? '恢复默认' : '恢复为 Dockge 自动同步')),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(
              onPressed: () {
                if (!_form.currentState!.validate()) return;
                final input = _endpoint.text.trim();
                Navigator.pop(context,
                    (_module, int.tryParse(input), _url(input)?.toString()));
              },
              child: const Text('保存并测试连接')),
        ],
      );
}
