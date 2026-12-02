import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/module/bound_docker_app.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../features/auth/presentation/auth_controller.dart';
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
  ScoutInstance get _instance =>
      (url: widget.app.baseUrl, stack: widget.app.stackName);

  @override
  void initState() {
    super.initState();
    Future.microtask(_connect);
  }

  Future<void> _connect() async {
    if (!mounted) return;
    final instance = _instance;
    try {
      final client = await ref.read(scoutClientProvider(instance).future);
      final status = await client.health();
      if (status['status'] != 'ok') throw const NetworkException('巡影健康检查未通过。');
      final bootstrap = await client.bootstrap();
      final needsSession = bootstrap['singleUser'] != true ||
          (bootstrap['remote'] == true && bootstrap['passwordSet'] == true);
      final hasCookie = needsSession && await client.hasCookie();
      if (!mounted) return;
      setState(() => _startupError = null);
      if (!client.isMock &&
          needsSession &&
          !hasCookie &&
          bootstrap['needsClaim'] != true) {
        await showScoutLogin(context, client,
            singleUser: bootstrap['singleUser'] == true);
        if (mounted) {
          refreshScout(ref, instance);
          ref.invalidate(scoutConfigProvider(instance));
        }
      }
    } catch (error) {
      if (mounted) setState(() => _startupError = error);
    }
  }

  void _select(int value) {
    setState(() => _tab = value);
    if (value == 3) {
      ref.invalidate(scoutBadgeProvider(_instance));
      ref.invalidate(scoutNotificationsProvider(_instance));
    }
  }

  @override
  Widget build(BuildContext context) {
    final instance = _instance;
    ref.watch(scoutClientProvider(instance));
    final mock = ref.watch(authProvider)?.isMock ?? false;
    final storage = ref.watch(scoutStorageProvider(instance));
    final config = ref.watch(scoutConfigProvider(instance));
    final storages = config.valueOrNull?.storages ?? const [];
    final readAt = ref.watch(scoutReadProvider(instance)).valueOrNull;
    final unread = ref
            .watch(scoutBadgeProvider(instance))
            .valueOrNull
            ?.any((date) => readAt == null || date.isAfter(readAt)) ??
        false;
    if (storages.isNotEmpty && !storages.any((drive) => drive.id == storage)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ref.read(scoutStorageProvider(instance)) == storage) {
          ref.read(scoutStorageProvider(instance).notifier).state =
              storages.first.id;
        }
      });
    }
    void settings() => _select(4);
    return Scaffold(
      appBar: AppBar(
        title: const Text('巡影 Scout', overflow: TextOverflow.ellipsis),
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
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cloud_outlined, size: 18),
                      const SizedBox(width: 4),
                      ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 85),
                          child: Text(
                              storages
                                      .where((drive) => drive.id == storage)
                                      .firstOrNull
                                      ?.label ??
                                  '工作区',
                              overflow: TextOverflow.ellipsis)),
                      const Icon(Icons.expand_more, size: 16),
                    ],
                  )),
            ),
          IconButton(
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
                  error: _startupError, retry: _connect, settings: settings)),
        Expanded(
          child: IndexedStack(index: _tab, children: [
            TickerMode(
                enabled: _tab == 0,
                child: ScoutSearchTab(instance: instance, settings: settings)),
            TickerMode(
                enabled: _tab == 1,
                child: ScoutLibraryTab(instance: instance, settings: settings)),
            TickerMode(
                enabled: _tab == 2,
                child: ScoutActivityTab(
                    instance: instance,
                    visible: _tab == 2,
                    storage: storage,
                    settings: settings)),
            TickerMode(
                enabled: _tab == 3,
                child: ScoutNotificationsTab(
                    instance: instance, settings: settings)),
            TickerMode(
                enabled: _tab == 4,
                child: ScoutSettingsTab(
                    instance: instance, app: widget.app, visible: _tab == 4)),
          ]),
        ),
      ]),
      bottomNavigationBar: NavigationBar(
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
      ),
    );
  }
}
