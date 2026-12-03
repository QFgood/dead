import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/network_exceptions.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/shell_motion.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/push/ntfy_realtime_service.dart';
import '../data/push/push_settings.dart';
import '../data/push/system_push.dart';
import 'widgets/ntfy_app_bridge.dart';

class PushSettingsPage extends ConsumerWidget {
  const PushSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final node = ref.watch(authProvider);
    final settings =
        node == null ? null : ref.watch(pushSettingsProvider(node.id));
    return Scaffold(
      appBar: AppBar(title: const Text('通知与推送')),
      body: settings?.when(
          data: (value) => _PushForm(
              key: ValueKey(node!.id), nodeId: node.id, settings: value),
          error: (error, _) =>
              Center(child: Text(NetworkException.describe(error))),
          loading: () => const Center(child: CircularProgressIndicator())),
    );
  }
}

class _PushForm extends ConsumerStatefulWidget {
  const _PushForm({super.key, required this.nodeId, required this.settings});
  final String nodeId;
  final PushSettings settings;

  @override
  ConsumerState<_PushForm> createState() => _PushFormState();
}

class _PushFormState extends ConsumerState<_PushForm> {
  final _form = GlobalKey<FormState>();
  late final _url = TextEditingController(text: widget.settings.url);
  late final _topics =
      TextEditingController(text: widget.settings.topics.join(','));
  late final _token = TextEditingController(text: widget.settings.token);
  late bool _background = widget.settings.background;
  bool _saving = false;
  bool _testing = false;

  @override
  void dispose() {
    _url.dispose();
    _topics.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _save({bool? background}) async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await savePushSettings(ref, widget.nodeId, (
        url: _url.text.trim(),
        topics: parseNtfyTopics(_topics.text)!,
        token: _token.text.trim(),
        background: background ?? _background,
      ));
      if (!mounted) return;
      ref.invalidate(pushSettingsProvider(widget.nodeId));
      if (background != null) setState(() => _background = background);
      showMessage(context, '通知设置已保存');
    } catch (error) {
      if (mounted) showFailure(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _test() async {
    if (_testing) return;
    setState(() => _testing = true);
    try {
      if (!await systemPush.requestPermission()) {
        if (mounted) showMessage(context, '请在系统设置中允许 DockDesk 通知。');
        return;
      }
      final now = DateTime.now();
      await systemPush.show(
          widget.nodeId,
          NtfyMessage('${now.microsecondsSinceEpoch}', 'dockdesk',
              'DockDesk 测试通知', '点击横幅打开通知中心', now));
    } catch (error) {
      if (mounted) showFailure(context, error);
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detected = ref.watch(discoveredNtfyProvider);
    final running = ref.watch(ntfyBackgroundActiveProvider);
    return Form(
      key: _form,
      child: ListView(padding: shellListPadding(context), children: [
        TextFormField(
            controller: _url,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
                labelText: 'ntfy 地址',
                helperText:
                    detected == null ? '留空时自动从 Dockge 发现' : '自动发现 $detected',
                helperMaxLines: 2),
            validator: (value) =>
                (value?.trim().isNotEmpty ?? false) && webUri(value!) == null
                    ? '请输入 HTTP 或 HTTPS 地址'
                    : null),
        const SizedBox(height: 12),
        TextFormField(
            controller: _topics,
            decoration: const InputDecoration(
                labelText: '订阅 Topic', helperText: '多个 Topic 用逗号分隔'),
            validator: (value) => parseNtfyTopics(value ?? '') == null
                ? '请填写有效的 Topic 名称'
                : null),
        const SizedBox(height: 12),
        TextFormField(
            controller: _token,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'ntfy Token（可选）')),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('后台常驻接收通知'),
            subtitle: Text(!supportsBackgroundPush
                ? '当前平台仅支持前台订阅'
                : running
                    ? 'Android 后台服务正在运行'
                    : 'Android 会显示一条静默的常驻通知'),
            value: supportsBackgroundPush && _background,
            onChanged: supportsBackgroundPush && !_saving
                ? (value) => _save(background: value)
                : null),
        FilledButton(
            onPressed: _saving ? null : () => _save(),
            child: const Text('保存通知设置')),
        OutlinedButton.icon(
            onPressed: supportsSystemPush && !_testing ? _test : null,
            icon: const Icon(Icons.notifications_active_outlined),
            label: const Text('发送测试弹窗')),
      ]),
    );
  }
}
