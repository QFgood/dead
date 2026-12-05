import 'package:flutter/material.dart';

import '../../../core/widgets/app_widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/oled_navigation_bar.dart';
import '../../../core/widgets/shell_motion.dart';
import '../../../core/module/bound_docker_app.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../features/auth/presentation/auth_controller.dart';
import '../../../features/desktop/presentation/stack_binding_dialog.dart';
import '../../../features/generic_docker/presentation/in_app_webview_page.dart';
import 'scout_providers.dart';
import 'tabs/scout_activity_tab.dart';
import 'tabs/scout_library_tab.dart';
import 'tabs/scout_notifications_tab.dart';
import 'tabs/scout_search_tab.dart';
import 'tabs/scout_settings_tab.dart';
import 'widgets/scout_feedback.dart';

class ScoutShellPage extends ConsumerStatefulWidget {
  const ScoutShellPage({super.key, required this.app});
  final BoundDockerApp app;

  @override
  ConsumerState<ScoutShellPage> createState() => _ScoutShellPageState();
}

class _ScoutShellPageState extends ConsumerState<ScoutShellPage> {
  int _tab = 0;
  Object? _startupError;
  ScoutInstance? get _instance {
    final url = widget.app.baseUrl;
    return url == null ? null : (url: url, stack: widget.app.stackName);
  }

  void _editConnection() =>
      editDockerBinding(context, ref, widget.app, connectionOnly: true);

  @override
  void initState() {
    super.initState();
    Future.microtask(_connect);
  }

  @override
  void didUpdateWidget(covariant ScoutShellPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.app.baseUrl != widget.app.baseUrl) {
      _startupError = null;
      Future.microtask(_connect);
    }
  }

  Future<void> _connect() async {
    if (!mounted) return;
    final instance = _instance;
    if (instance == null) return;
    try {
      final client = await ref.read(scoutClientProvider(instance).future);
      final status = await client.health();
      if (status['status'] != 'ok') throw const NetworkException('巡影健康检查未通过。');
      final bootstrap = await client.bootstrap();
      final needsSession = bootstrap['singleUser'] != true ||
          (bootstrap['remote'] == true && bootstrap['passwordSet'] == true);
      final hasCookie = needsSession && await client.hasCookie();
      if (!mounted || instance != _instance) return;
      setState(() => _startupError = null);
      if (!client.isMock &&
          needsSession &&
          !hasCookie &&
          bootstrap['needsClaim'] != true) {
        await showScoutLogin(context, client,
            singleUser: bootstrap['singleUser'] == true);
        if (mounted && instance == _instance) {
          refreshScout(ref, instance);
          ref.read(scoutPosterAuthRevisionProvider(instance).notifier).state++;
          ref.invalidate(scoutConfigProvider(instance));
        }
      }
    } catch (error) {
      if (mounted && instance == _instance) {
        setState(() => _startupError = error);
      }
    }
  }

  void _select(int value) {
    setState(() => _tab = value);
    final instance = _instance;
    if (value == 3 && instance != null) {
      ref.invalidate(scoutBadgeProvider(instance));
      ref.invalidate(scoutNotificationsProvider(instance));
    }
  }

  @override
  Widget build(BuildContext context) {
    final instance = _instance;
    if (instance == null) {
      return Scaffold(
          appBar: AppBar(title: const Text('巡影 Scout')),
          body: Padding(
              padding: const EdgeInsets.all(16),
              child: ScoutFeedback(
                  error: const NetworkException('未检测到端口，请在连接配置填写端口或 URL。'),
                  settings: _editConnection)));
    }
    ref.watch(scoutClientProvider(instance));
    final mock =
        ref.watch(authProvider.select((node) => node?.isMock ?? false));
    final storage = ref.watch(scoutStorageProvider(instance));
    final config = ref.watch(scoutConfigProvider(instance));
    final storages = config.valueOrNull?.storages ?? const [];
    if (storages.isNotEmpty && !storages.any((drive) => drive.id == storage)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ref.read(scoutStorageProvider(instance)) == storage) {
          ref.read(scoutStorageProvider(instance).notifier).state =
              storages.first.id;
        }
      });
    }
    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('巡影 Scout', overflow: TextOverflow.ellipsis),
            if (storages.length >= 2)
              Text(
                storages
                        .where((drive) => drive.id == storage)
                        .firstOrNull
                        ?.label ??
                    '工作区',
                style: Theme.of(context).textTheme.labelSmall,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
        leading: IconButton(
            tooltip: '返回桌面',
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.arrow_back)),
        actions: [
          if (storages.length >= 2)
            PopupMenuButton<String>(
              tooltip: '切换网盘工作区',
              initialValue: storage,
              onSelected: (value) => ref
                  .read(scoutStorageProvider(instance).notifier)
                  .state = value,
              itemBuilder: (context) => [
                for (final drive in storages)
                  PopupMenuItem(value: drive.id, child: Text(drive.label)),
              ],
              style: AppBarAction.styleOf(context),
              icon: const Icon(Icons.cloud_outlined, size: 19),
            ),
          if (storages.length >= 2) const SizedBox(width: 8),
          AppBarAction(
              tooltip: '打开原版 WebUI',
              onPressed: () =>
                  openWebPanel(context, '巡影 WebUI', instance.url, mock: mock),
              icon: const Icon(Icons.public)),
        ],
      ),
      body: Column(children: [
        if (_startupError != null)
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: ScoutFeedback(
                  error: _startupError,
                  instance: instance,
                  retry: _connect,
                  settings: _editConnection)),
        Expanded(
          child:
              FadeIndexedStack(key: ValueKey(instance), index: _tab, children: [
            ScoutSearchTab(
                instance: instance,
                settings: _editConnection,
                visible: _tab == 0,
                onWorkCleaned: () => _select(1)),
            ScoutLibraryTab(instance: instance, settings: _editConnection),
            ScoutActivityTab(
                instance: instance,
                visible: _tab == 2,
                storage: storage,
                settings: _editConnection),
            ScoutNotificationsTab(
                instance: instance, settings: _editConnection),
            ScoutSettingsTab(
                app: widget.app,
                instance: instance,
                visible: _tab == 4,
                editConnection: _editConnection),
          ]),
        ),
      ]),
      bottomNavigationBar: Consumer(builder: (context, ref, _) {
        final readAt = ref.watch(scoutReadProvider(instance)).valueOrNull;
        final unread = ref.watch(scoutBadgeProvider(instance).select((badge) =>
            badge.valueOrNull
                ?.any((date) => readAt == null || date.isAfter(readAt)) ??
            false));
        return OledNavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _select,
          destinations: [
            const NavigationDestination(icon: Icon(Icons.search), label: '搜索'),
            const NavigationDestination(
                icon: Icon(Icons.video_library_outlined), label: '媒体库'),
            const NavigationDestination(
                icon: Icon(Icons.bolt_outlined), label: '活动'),
            NavigationDestination(
                icon: Badge(
                    isLabelVisible: unread,
                    child: const Icon(Icons.notifications_none)),
                label: '动态'),
            const NavigationDestination(
                icon: Icon(Icons.settings_outlined), label: '设置'),
          ],
        );
      }),
    );
  }
}
