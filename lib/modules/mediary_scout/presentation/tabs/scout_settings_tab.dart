import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/module/bound_docker_app.dart';
import '../../../../core/widgets/shell_motion.dart';
import '../../../../core/widgets/tactile_card.dart';
import '../../../../core/network/network_exceptions.dart';
import '../../../../core/storage/prefs_store.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../../../features/auth/presentation/auth_controller.dart';
import '../../../../features/desktop/data/push/push_settings.dart';
import '../../../../features/generic_docker/presentation/in_app_webview_page.dart';
import '../../data/models/scout_config.dart';
import '../../data/scout_api_client.dart';
import '../scout_providers.dart';
import '../widgets/drive_qr_bind_dialog.dart';
import '../widgets/scout_feedback.dart';

class ScoutSettingsTab extends ConsumerStatefulWidget {
  const ScoutSettingsTab(
      {super.key,
      required this.app,
      required this.instance,
      required this.visible,
      required this.editConnection});
  final BoundDockerApp app;
  final ScoutInstance instance;
  final bool visible;
  final VoidCallback editConnection;

  @override
  ConsumerState<ScoutSettingsTab> createState() => _ScoutSettingsTabState();
}

class _ScoutSettingsTabState extends ConsumerState<ScoutSettingsTab> {
  bool _busy = false, _cookie = false;
  String _auth = '等待连接';
  Object? _pingError;
  List<Json> _metadata = const [];
  Json _attention = const {};

  ScoutInstance get _instance => widget.instance;

  @override
  void initState() {
    super.initState();
    if (widget.visible) Future.microtask(_diagnostics);
  }

  @override
  void didUpdateWidget(covariant ScoutSettingsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible &&
        (!oldWidget.visible || oldWidget.instance != _instance)) {
      Future.microtask(_diagnostics);
    }
  }

  Future<void> _diagnostics() async {
    if (!mounted) return;
    try {
      final client = await ref.read(scoutClientProvider(_instance).future);
      final cookie = await client.hasCookie();
      final info = await client.bootstrap();
      if (!mounted) return;
      setState(() {
        _cookie = cookie;
        _auth = cookie
            ? 'Cookie 会话已登录'
            : info['needsClaim'] == true
                ? '需要初始化实例'
                : info['singleUser'] == true && info['remote'] != true
                    ? '局域网直通'
                    : '需要巡影登录';
        _pingError = null;
      });
      final storage = ref.read(scoutStorageProvider(_instance));
      final metadata = await client.metadataHealth();
      final attention = await client.attention(storage);
      if (mounted) {
        setState(() {
          _metadata = metadata;
          _attention = attention;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _pingError = error);
    }
  }

  Future<void> _run(Future<void> Function(ScoutClient client) action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final client = await ref.read(scoutClientProvider(_instance).future);
      if (mounted) await action(client);
    } catch (error) {
      if (mounted) showFailure(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _login(ScoutClient client) async {
    final bootstrap = await client.bootstrap();
    if (!mounted) return;
    if (bootstrap['needsClaim'] == true) {
      openWebPanel(context, '初始化巡影', '${_instance.url}/login',
          mock: client.isMock);
      return;
    }
    await showScoutLogin(context, client,
        singleUser: bootstrap['singleUser'] == true);
    if (!mounted) return;
    ref.read(scoutPosterAuthRevisionProvider(_instance).notifier).state++;
    ref.invalidate(scoutConfigProvider(_instance));
    refreshScout(ref, _instance);
    await _diagnostics();
  }

  Future<void> _bind(ScoutClient client) async {
    final brand = await showModalBottomSheet<DriveBrand>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              for (final brand in DriveBrand.values)
                ListTile(
                    leading: const Icon(Icons.cloud_outlined),
                    title: Text(brand.label),
                    onTap: () => Navigator.pop(context, brand)),
            ])));
    if (!mounted || brand == null) return;
    final bound = await showDialog<bool>(
        context: context,
        builder: (context) => DriveQrBindDialog(client: client, brand: brand));
    if (!mounted || bound != true) return;
    ref.invalidate(scoutConfigProvider(_instance));
    await _diagnostics();
    if (mounted) showMessage(context, '${brand.label}已绑定');
  }

  Future<void> _editPreferences(ScoutClient client, ScoutConfig config) async {
    final patch = await showDialog<Json>(
        context: context,
        builder: (context) => _PreferencesDialog(config: config));
    if (patch == null || patch.isEmpty || !mounted) return;
    await client.updateConfig(patch);
    if (!mounted) return;
    ref.invalidate(scoutConfigProvider(_instance));
    showMessage(context, '获取偏好已保存');
  }

  Future<void> _syncPush(ScoutClient client) async {
    final existing = await client.config();
    if (!mounted) return;
    if (existing.ntfyUrl.isNotEmpty) {
      showMessage(context, '巡影已配置 ntfy 推送。');
      return;
    }
    final channel = await ref.read(registeredPushChannelProvider.future);
    if (!mounted) return;
    if (channel?.publishUrl == null || channel!.publishToken.isEmpty) {
      showMessage(context, '请先在宿主设置中注册 Dockge 推送通道。');
      return;
    }
    final configured = await client.updateConfig({
      'push': {
        'ntfy': {
          'url': channel.publishUrl.toString(),
          'topic': 'mediary-scout',
          'token': channel.publishToken,
          'onlyIfUnset': true,
        }
      }
    });
    if (!mounted) return;
    if (configured.ntfyUrl.isEmpty) {
      showMessage(context, '巡影未保存 ntfy 设置，请确认已升级巡影。');
      return;
    }
    ref.invalidate(scoutConfigProvider(_instance));
    showMessage(context, '巡影 ntfy 推送已配置');
  }

  Future<void> _poster() async {
    final value = await _input(context,
        title: 'TMDB 海报镜像',
        label: 'HTTP(S) 图片前缀',
        initial: ref.read(scoutPosterPrefixProvider(_instance)).valueOrNull ??
            'https://image.tmdb.org/t/p/w342');
    if (value == null || !mounted) return;
    final uri = webUri(value);
    if (uri == null) {
      showMessage(context, '请输入有效的 HTTP(S) 地址');
      return;
    }
    final node = ref.read(authProvider)?.id ?? '';
    await ref
        .read(prefsStoreProvider)
        .write(scoutPreferenceKey(node, _instance, 'poster'), uri.toString());
    if (mounted) ref.invalidate(scoutPosterPrefixProvider(_instance));
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(scoutConfigProvider(_instance));
    final client = ref.watch(scoutClientProvider(_instance)).valueOrNull;
    final mock = client?.isMock ?? false;
    final storage = ref.watch(scoutStorageProvider(_instance));
    ref.listen(scoutStorageProvider(_instance), (before, after) {
      if (widget.visible) _diagnostics();
    });
    return ListView(padding: shellListPadding(context), children: [
      Text('巡影设置', style: Theme.of(context).textTheme.headlineSmall),
      const SectionTitle('连接配置'),
      TactileCard(
          child: Column(children: [
        ListTile(
          leading: const Icon(Icons.dns_outlined),
          title: const Text('实例地址'),
          subtitle: Text('${_instance.url}\n${widget.app.endpointSource}'),
          isThreeLine: true,
          trailing: const Icon(Icons.edit_outlined),
          onTap: widget.editConnection,
        ),
        ListTile(
            leading: const Icon(Icons.key_outlined),
            title: const Text('Agent API Token'),
            subtitle: Text(mock
                ? '使用演示凭据'
                : client?.hasToken == true
                    ? '已配置'
                    : '未配置'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _busy
                ? null
                : () => configureScoutToken(context, ref, _instance)),
        ListTile(
            leading: const Icon(Icons.lock_outline),
            title: Text(_auth),
            subtitle: Text(_cookie ? '可重新登录' : '管理 Web 会话'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _busy ? null : () => _run(_login)),
        ListTile(
            leading: const Icon(Icons.image_outlined),
            title: const Text('TMDB 海报镜像'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _poster),
      ])),
      if (_pingError != null)
        Padding(
            padding: const EdgeInsets.only(top: 10),
            child: ScoutFeedback(
                error: _pingError,
                instance: _instance,
                retry: _diagnostics,
                settings: widget.editConnection)),
      if (!mock && config.valueOrNull != null)
        ListTile(
          leading: const Icon(Icons.notifications_outlined),
          title: const Text('同步 DockDesk 推送通道'),
          subtitle: Text(config.valueOrNull!.ntfyUrl.isNotEmpty
              ? '巡影已配置 ntfy 推送'
              : '将巡影通知发送到手机横幅'),
          onTap: _busy || config.valueOrNull!.ntfyUrl.isNotEmpty
              ? null
              : () => _run(_syncPush),
        ),
      const SectionTitle('网盘绑定'),
      TactileCard(
          child: Column(children: [
        for (final drive
            in config.valueOrNull?.storages ?? const <ScoutStorage>[])
          ListTile(
              leading: const Icon(Icons.cloud_outlined),
              title: Text(drive.label),
              trailing: drive.id == storage
                  ? const Icon(Icons.check_circle_outline)
                  : null),
        ListTile(
            leading: const Icon(Icons.qr_code_scanner),
            title: const Text('扫码添加网盘'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _busy ? null : () => _run(_bind)),
      ])),
      const SectionTitle('快捷配置'),
      config.when(
        loading: () => const ScoutFeedback(),
        error: (error, _) => ScoutFeedback(
            error: error,
            instance: _instance,
            settings: widget.editConnection,
            retry: () => ref.invalidate(scoutConfigProvider(_instance))),
        data: (data) => TactileCard(
            child: Column(children: [
          ListTile(
              leading: const Icon(Icons.tune),
              title: const Text('画质、语言与每日巡检'),
              subtitle: Text([
                data.quality == 'high'
                    ? '高画质'
                    : data.quality == 'medium'
                        ? '均衡'
                        : '默认画质',
                if (data.language.isNotEmpty) data.language,
                if (data.sweepTime.isNotEmpty) data.sweepTime
              ].join(' · ')),
              trailing: const Icon(Icons.edit_outlined),
              onTap: _busy
                  ? null
                  : () => _run((client) => _editPreferences(client, data))),
          Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _run((client) async {
                                await client.patrol();
                                if (mounted) {
                                  refreshScout(ref, _instance);
                                  if (context.mounted) {
                                    showMessage(context, '已触发全量巡检');
                                  }
                                }
                              }),
                      icon: const Icon(Icons.radar),
                      label: const Text('立即全量巡检')))),
        ])),
      ),
      const SectionTitle('元数据连接'),
      TactileCard(
          child: Column(children: [
        if (_metadata.isEmpty) const ListTile(title: Text('暂无健康状态')),
        for (final service in _metadata)
          ListTile(
            leading: Icon(Icons.circle,
                size: 10,
                color: service['ok'] == true
                    ? AppColors.of(context).statusRunning
                    : AppColors.of(context).statusError),
            title: Text(jsonString(service['service'])),
            trailing: Text(service['latencyMs'] == null
                ? '—'
                : '${service['latencyMs']} ms'),
          ),
      ])),
      if ((jsonInt(_attention['count']) ?? 0) > 0) ...[
        const SectionTitle('待处理提醒'),
        TactileCard(
            child: Column(children: [
          for (final item in jsonList(_attention['items']).map(jsonMap))
            ListTile(
                leading: Icon(Icons.warning_amber,
                    color: AppColors.of(context).statusWarning),
                title: Text(jsonString(item['title'], '请检查工作区状态'))),
        ])),
      ],
      const SizedBox(height: 12),
      OutlinedButton.icon(
          onPressed: () => openWebPanel(
              context, '完整 Web 设置', '${_instance.url}/settings',
              mock: mock),
          icon: const Icon(Icons.open_in_browser),
          label: const Text('打开完整 Web 设置页')),
    ]);
  }
}

Future<String?> _input(BuildContext context,
    {required String title, required String label, required String initial}) {
  var value = initial;
  return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
            title: Text(title),
            content: TextFormField(
                initialValue: initial,
                decoration: InputDecoration(labelText: label),
                onChanged: (text) => value = text,
                onFieldSubmitted: (text) => Navigator.pop(context, text)),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('取消')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, value),
                  child: const Text('保存')),
            ],
          ));
}

class _PreferencesDialog extends StatefulWidget {
  const _PreferencesDialog({required this.config});
  final ScoutConfig config;
  @override
  State<_PreferencesDialog> createState() => _PreferencesDialogState();
}

class _PreferencesDialogState extends State<_PreferencesDialog> {
  late String _quality = widget.config.quality;
  late String _language = widget.config.language;
  late String _time = widget.config.sweepTime;
  String? _error;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('编辑获取偏好'),
        content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
              value: ['high', 'medium'].contains(_quality) ? _quality : null,
              decoration: const InputDecoration(labelText: '画质偏好'),
              items: const [
                DropdownMenuItem(value: 'high', child: Text('高画质')),
                DropdownMenuItem(value: 'medium', child: Text('均衡'))
              ],
              onChanged: (value) => setState(() => _quality = value!)),
          const SizedBox(height: 12),
          TextFormField(
              initialValue: _language,
              decoration:
                  const InputDecoration(labelText: '语言偏好', hintText: 'zh-CN'),
              onChanged: (value) => _language = value.trim()),
          const SizedBox(height: 12),
          TextFormField(
              initialValue: _time,
              decoration: InputDecoration(
                  labelText: '每日巡检时间', hintText: 'HH:mm', errorText: _error),
              onChanged: (value) => _time = value.trim()),
        ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(
              onPressed: () {
                if (_time != widget.config.sweepTime &&
                    !RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(_time)) {
                  setState(() => _error = '请输入 HH:mm');
                  return;
                }
                Navigator.pop(context, {
                  if (_quality != widget.config.quality)
                    'qualityPreference': _quality,
                  if (_language != widget.config.language)
                    'preferredLanguage': _language,
                  if (_time != widget.config.sweepTime) 'dailySweepTime': _time,
                });
              },
              child: const Text('保存偏好')),
        ],
      );
}
