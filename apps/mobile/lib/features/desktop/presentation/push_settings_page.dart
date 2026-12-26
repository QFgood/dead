import 'package:dockdesk/core/widgets/dock_button.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/network_exceptions.dart';
import '../../../core/widgets/app_widgets.dart';
import '../../../core/widgets/shell_motion.dart';
import '../../../core/widgets/surface_card.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/host_notice_providers.dart';
import '../data/node_overview_client.dart';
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
      appBar: AppBar(leading: dockBackAction(context), title: const Text('通知与推送')),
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
  bool _remoteTesting = false;

  @override
  void dispose() {
    _url.dispose();
    _topics.dispose();
    _token.dispose();
    super.dispose();
  }

  void _showPushError(Object error) {
    final details = pushErrorDetails(error);
    recordPushDiagnostic(ref, details);
    showMessage(context, details);
  }

  Future<void> _save({bool? background}) async {
    if (_saving || background == null && !_form.currentState!.validate()) {
      return;
    }
    setState(() => _saving = true);
    try {
      if (background == true && !await systemPush.requestPermission()) {
        if (mounted) {
          _showPushError(const NetworkException(
              'POST_NOTIFICATIONS 未授权，请在系统或卓易通设置中允许 DockDesk 通知。'));
        }
        return;
      }
      if (!mounted) return;
      await savePushSettings(ref, widget.nodeId, (
        url: background == null ? _url.text.trim() : widget.settings.url,
        topics: background == null
            ? parseNtfyTopics(_topics.text)!
            : widget.settings.topics,
        token: background == null ? _token.text.trim() : widget.settings.token,
        background: background ?? _background,
      ));
      if (!mounted) return;
      ref.invalidate(pushSettingsProvider(widget.nodeId));
      if (background != null) setState(() => _background = background);
      showMessage(context, '通知设置已保存');
    } catch (error) {
      if (mounted) _showPushError(error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _test() async {
    if (_testing) return;
    setState(() => _testing = true);
    try {
      if (!await systemPush.requestPermission()) {
        if (mounted) {
          _showPushError(
              const NetworkException('通知权限未授权，请在系统或卓易通设置中允许 DockDesk 通知。'));
        }
        return;
      }
      await systemPush.verifyBannerSettings();
      final now = DateTime.now();
      await systemPush.show(
          widget.nodeId,
          NtfyMessage('${now.microsecondsSinceEpoch}', 'dockdesk',
              'DockDesk 测试通知', '点击横幅打开通知中心', now));
    } catch (error) {
      if (mounted) _showPushError(error);
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _testChannel() async {
    final client = ref.read(nodeOverviewProvider);
    if (_remoteTesting || client is! RestNodeOverviewClient) return;
    setState(() => _remoteTesting = true);
    try {
      final id = await client.testPushChannel();
      if (!mounted) return;
      ref.invalidate(hostNoticeFeedProvider);
      final inbox = NtfyInbox();
      for (var attempt = 0; attempt < 12; attempt++) {
        final messages = await inbox.load(widget.nodeId);
        if (!mounted) return;
        if (messages.any((message) => message.id == id)) {
          showMessage(context, '手机已收到推送，Dockge 已记录。请查看系统横幅。');
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      if (mounted) {
        final last = ref.read(ntfyDiagnosticsProvider).firstOrNull;
        showMessage(
            context,
            'Dockge 已记录，但手机尚未收到实时消息。'
            '${last == null ? "" : "\n$last"}');
      }
    } catch (error) {
      if (mounted) _showPushError(error);
    } finally {
      if (mounted) setState(() => _remoteTesting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final registration = ref.watch(registeredPushChannelProvider);
    final channel = registration.valueOrNull;
    final builtIn = channel?.builtIn == true;
    final transport = ref.watch(ntfyTransportProvider);
    final connected = transport != null;
    final diagnostics = ref.watch(ntfyDiagnosticsProvider);
    final running = ref.watch(ntfyBackgroundActiveProvider);
    final mock = ref.watch(authProvider)?.isMock == true;
    final String status;
    if (mock) {
      status = '演示模式';
    } else if (builtIn) {
      status = connected ? '已连接内置推送通道（$transport）' : '正在连接内置推送通道';
    } else if (connected) {
      status = '已连接外部推送通道（$transport）';
    } else if (registration.isLoading) {
      status = '正在连接 Dockge';
    } else {
      status = '推送通道未连接';
    }

    return ListView(padding: shellListPadding(context), children: [
      SurfaceCard(
        child: Column(children: [
          ListTile(
            leading: Icon(
                connected ? Icons.check_circle_outline : Icons.hub_outlined,
                color: connected ? const Color(0xFF22C55E) : null),
            title: Text(status),
            subtitle: Text(channel?.url.toString() ??
                (registration.hasError
                    ? pushErrorDetails(registration.error!)
                    : '登录支持内置推送的 Dockge 后自动连接')),
            trailing: channel == null && !registration.isLoading && !mock
                ? DockIconButton(
                    tooltip: '重新连接',
                    icon: const Icon(Icons.refresh),
                    onPressed: () =>
                        ref.invalidate(registeredPushChannelProvider),
                  )
                : null,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.phonelink_ring_outlined),
            title: const Text('后台常驻接收通知'),
            subtitle: Text(!supportsBackgroundPush
                ? '当前平台仅支持前台订阅'
                : running
                    ? 'Android 后台服务正在运行'
                    : _background
                        ? '后台服务未运行，前台仍可接收通知'
                        : '开启后显示一条静默常驻通知'),
            value: supportsBackgroundPush && _background,
            onChanged: supportsBackgroundPush && !_saving && !mock
                ? (value) => _save(background: value)
                : null,
          ),
        ]),
      ),
      const SizedBox(height: 16),
      DockPrimaryButton(
        onPressed: channel != null &&
                !_remoteTesting &&
                (builtIn || widget.settings.url.isEmpty)
            ? _testChannel
            : null,
        icon: const Icon(Icons.send_outlined),
        child: Text(_remoteTesting ? '正在测试…' : '全链路测试推送'),
      ),
      const SizedBox(height: 8),
      DockSecondaryButton(
        onPressed: supportsSystemPush && !_testing ? _test : null,
        icon: const Icon(Icons.notifications_active_outlined),
        child: const Text('本地测试弹窗'),
      ),
      const SizedBox(height: 12),
      if (connected &&
          channel != null &&
          channel.builtIn &&
          channel.publishUrl != null &&
          channel.publishToken.trim().isNotEmpty) ...[
        _UptimeKumaGuide(url: channel.publishUrl!, token: channel.publishToken),
        const SizedBox(height: 12),
      ],
      SurfaceCard(
        child: ExpansionTile(
          leading: const Icon(Icons.tune_rounded),
          title: const Text('高级调试'),
          shape: const Border(),
          collapsedShape: const Border(),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: [
            if (builtIn)
              Text('内置通道已自动配置。下方设置供旧版 Dockge 使用。',
                  style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            if (registration.hasError)
              SelectableText(pushErrorDetails(registration.error!)),
            if (diagnostics.isNotEmpty) SelectableText(diagnostics.join('\n')),
            const SizedBox(height: 8),
            Form(
              key: _form,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _url,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(labelText: 'ntfy 地址'),
                      validator: (value) =>
                          (value?.trim().isNotEmpty ?? false) &&
                                  webUri(value!) == null
                              ? '请输入 HTTP 或 HTTPS 地址'
                              : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _topics,
                      decoration: const InputDecoration(labelText: '订阅 Topic'),
                      validator: (value) => parseNtfyTopics(value ?? '') == null
                          ? '请填写有效的 Topic 名称'
                          : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _token,
                      obscureText: true,
                      decoration:
                          const InputDecoration(labelText: 'ntfy Token（可选）'),
                    ),
                    const SizedBox(height: 10),
                    DockSecondaryButton(
                      onPressed: _saving ? null : () => _save(),
                      child: const Text('保存调试设置'),
                    ),
                  ]),
            ),
          ],
        ),
      ),
    ]);
  }
}

class _UptimeKumaGuide extends StatelessWidget {
  const _UptimeKumaGuide({required this.url, required this.token});

  final Uri url;
  final String token;

  @override
  Widget build(BuildContext context) => SurfaceCard(
        child: ExpansionTile(
          title: const Text('接入 Uptime Kuma（官方版）'),
          shape: const Border(),
          collapsedShape: const Border(),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: [
            const Text('在 Uptime Kuma 中新增 ntfy 通知，填写服务器地址'),
            SelectableText(url.toString()),
            const Text('同一 Docker 网络可用 http://dockge:5001/ntfy'),
            const SizedBox(height: 8),
            const SelectableText('Topic：uptime-kuma'),
            Row(children: [
              const Expanded(child: Text('Access Token：••••••••')),
              DockIconButton(
                tooltip: '复制发布令牌',
                icon: const Icon(Icons.copy_rounded),
                onPressed: () async {
                  try {
                    await Clipboard.setData(ClipboardData(text: token));
                    if (context.mounted) showMessage(context, '已复制发布令牌');
                  } catch (_) {
                    if (context.mounted) showMessage(context, '复制失败，请重试');
                  }
                },
              ),
            ]),
          ],
        ),
      );
}
