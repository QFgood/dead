import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:dockdesk/app.dart';
import 'package:dockdesk/core/module/bound_docker_app.dart';
import 'package:dockdesk/core/network/network_exceptions.dart';
import 'package:dockdesk/modules/mediary_scout/presentation/widgets/scout_feedback.dart';
import 'package:dockdesk/core/widgets/oled_navigation_bar.dart';
import 'package:dockdesk/features/auth/domain/server_node.dart';
import 'package:dockdesk/features/auth/presentation/auth_controller.dart';
import 'package:dockdesk/features/generic_docker/presentation/in_app_webview_page.dart';
import 'package:dockdesk/modules/mediary_scout/data/scout_mock_client.dart';
import 'package:dockdesk/modules/mediary_scout/presentation/scout_providers.dart';
import 'package:dockdesk/modules/mediary_scout/presentation/scout_shell_page.dart';
import 'package:dockdesk/features/desktop/data/host_notice_providers.dart';
import 'package:dockdesk/features/desktop/data/node_overview_client.dart';
import 'package:dockdesk/features/desktop/data/push/push_settings.dart';
import 'package:dockdesk/features/desktop/presentation/push_settings_page.dart';
import 'package:dockdesk/features/desktop/presentation/widgets/ntfy_app_bridge.dart';
import 'package:flutter/services.dart' show SystemChannels;
import 'package:dockdesk/features/desktop/domain/host_notice.dart';
import 'package:dockdesk/features/desktop/domain/system_stats.dart';
import 'package:dockdesk/features/desktop/presentation/widgets/host_system_card.dart';
import 'package:dockdesk/features/desktop/presentation/widgets/system_history_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(AndroidFlutterLocalNotificationsPlugin.registerWith);
  final dispatcher =
      TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher;
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    dispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
  });
  tearDown(dispatcher.clearAccessibilityFeaturesTestValue);
  _scoutFlow();
  testWidgets(
      'Scout 401 explains how to sign in without exposing a Token field',
      (tester) async {
    await tester.pumpWidget(const ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: ScoutFeedback(
            error: NetworkException('身份验证失败', status: 401),
            instance: (url: 'http://192.168.1.10:3004', stack: 'scout'),
          ),
        ),
      ),
    ));
    expect(find.text('请求失败 (http://192.168.1.10:3004)'), findsOneWidget);
    expect(find.text('登录巡影'), findsOneWidget);
    expect(find.text('去填 Token'), findsNothing);
  });

  testWidgets('Mock login can exercise a two-factor challenge', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.padding = const FakeViewPadding(bottom: 24);
    addTearDown(tester.view.resetPadding);
    _reduceMotion(tester);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ProviderScope(child: DockDeskApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('高级选项'));
    await tester.pumpAndSettle();
    final demoTwoFactor = find.text('演示双重验证');
    await _reveal(tester, demoTwoFactor);
    await tester.tap(demoTwoFactor);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('双重身份验证'), findsOneWidget);
    expect(find.text('演示验证码 123456'), findsOneWidget);
    final otp = find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(TextField));
    await tester.enterText(otp, '123456');
    await tester.pump();
    await tester.tap(find.text('验证'));
    await tester.pumpAndSettle();
    expect(find.text('巡影 Scout'), findsOneWidget);
    final navigation = find.byType(OledNavigationBar);
    expect(tester.getRect(navigation).bottom, 844);
    final dock = find.descendant(
      of: navigation,
      matching: find.byType(prism.NavigationDock),
    );
    expect(tester.getRect(dock).bottom,844);
    expect(tester.takeException(), isNull);
  });

  testWidgets('OLED dashboard rests when no metrics or interaction change',
      (tester) async {
    _mobileViewport(tester);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures();
    await _loginDemo(tester);
    final navigation = find.byType(OledNavigationBar);
    final glow = find.byType(prism.NavigationDock);
    expect(glow, findsOneWidget);
    expect(Theme.of(tester.element(navigation)).scaffoldBackgroundColor,
        Colors.black);
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.binding.hasScheduledFrame, isFalse);

    await _tapTab(tester, '设置');
    expect(tester.widget<OledNavigationBar>(navigation).selectedIndex, 2);
    expect(glow, findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets(
      'Mock desktop shows system history and keeps Stack binding in Settings',
      (tester) async {
    _mobileViewport(tester);
    _reduceMotion(tester);
    await _loginDemo(tester);
    expect(find.byType(SystemHistoryChart), findsOneWidget);
    expect(
        tester
            .widget<SystemHistoryChart>(find.byType(SystemHistoryChart))
            .samples,
        hasLength(24));
    expect(find.text('CPU 占用'), findsOneWidget);
    expect(find.text('内存占用'), findsOneWidget);
    expect(find.text('巡影 Scout'), findsOneWidget);
    expect(find.text('容器'), findsNothing);
    expect(find.text('alist'), findsNothing);
    expect(find.textContaining('其他 Docker 服务'), findsNothing);
    expect(find.text('192.168.1.10:5001'), findsOneWidget);
    expect(find.text('HomeLab-NAS'), findsOneWidget);
    expect(tester.widget<Text>(find.text('mediary-scout · :18080')).overflow,
        isNot(TextOverflow.ellipsis));
    final address = tester.widget<Text>(find.text('192.168.1.10:5001'));
    expect(address.maxLines, 1);
    expect(address.overflow, TextOverflow.ellipsis);

    await _tapTab(tester, '设置');
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark);
    await tester.tap(find.text('应用端口管理'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('alist'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自动识别'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('巡影 Scout').last);
    await tester.pumpAndSettle();
    final portField = find.byWidgetPredicate((widget) =>
        widget is TextField && widget.decoration?.labelText == '端口号或完整 URL');
    await tester.enterText(portField, '5312');
    await tester.tap(find.text('保存并测试连接'));
    await tester.pumpAndSettle();
    expect(
        find.text('巡影 Scout · 手动覆盖\nhttp://192.168.1.10:5312'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tapTab(tester, '桌面');
    expect(find.text('alist · :5312'), findsOneWidget);
    expect(find.text('qbittorrent'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Global settings persist and apply the Scout service port',
      (tester) async {
    _mobileViewport(tester);
    _reduceMotion(tester);
    final clientUrls = <String>[];
    await _loginDemo(tester, overrides: [
      scoutClientProvider.overrideWith((ref, instance) {
        clientUrls.add(instance.url);
        return ScoutMockClient();
      }),
    ]);
    final container =
        ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    final auth = container.read(authProvider.notifier);
    BoundDockerApp scout() => container
        .read(stacksProvider)
        .singleWhere((app) => app.matchedModuleId == 'mediary_scout');

    await _tapTab(tester, '设置');
    final settings = find.text('巡影服务端口');
    await _reveal(tester, settings);
    expect(find.text('http://192.168.1.10:18080\nDockge 自动同步'), findsOneWidget);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    final input = find.widgetWithText(TextField, '端口号或完整 URL');
    await tester.enterText(input, '19090');
    await tester.tap(find.text('保存并测试连接'));
    await tester.pumpAndSettle();
    expect(find.text('http://192.168.1.10:19090\n手动覆盖'), findsOneWidget);
    expect((await auth.bindingFor(scout()))['port'], 19090);

    await auth.sync();
    await tester.pumpAndSettle();
    expect(scout().baseUrl, 'http://192.168.1.10:19090');
    await _tapTab(tester, '桌面');
    await tester.tap(find.text('巡影 Scout'));
    await tester.pumpAndSettle();
    final page = find.byType(ScoutShellPage);
    expect(tester.widget<ScoutShellPage>(page).app.baseUrl,
        'http://192.168.1.10:19090');
    expect(clientUrls, contains('http://192.168.1.10:19090'));
    await tester.tap(find.byTooltip('打开巡影 Web 设置'));
    await tester.pumpAndSettle();
    expect(tester.widget<InAppWebViewPage>(find.byType(InAppWebViewPage)).url,
        'http://192.168.1.10:19090/settings');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('返回桌面'));
    await tester.pumpAndSettle();

    await _tapTab(tester, '设置');
    await _reveal(tester, settings);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    await tester.tap(find.text('恢复默认'));
    await tester.pumpAndSettle();
    expect(find.text('http://192.168.1.10:18080\nDockge 自动同步'), findsOneWidget);
    expect((await auth.bindingFor(scout()))['port'], isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Kuma filter shows the monitor, severity and source name',
      (tester) async {
    _mobileViewport(tester);
    final now = DateTime.now();
    await _loginDemo(tester, overrides: [
      hostNoticeFeedProvider.overrideWith((ref) async => (
            partial: false,
            notices: [
              HostNotice(
                  id: 'k1',
                  source: 'uptime_kuma',
                  sourceName: 'NAS monitoring',
                  level: 'error',
                  title: 'NAS Down',
                  summary: 'Timeout',
                  createdAt: now),
              HostNotice(
                  id: 's1',
                  source: 'system',
                  title: 'CPU warning',
                  summary: '',
                  createdAt: now),
            ]
          )),
    ]);
    await _tapTab(tester, '通知');
    expect(find.text('CPU warning'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Uptime Kuma'));
    await tester.pumpAndSettle();
    expect(find.text('CPU warning'), findsNothing);
    expect(find.text('NAS monitoring'), findsOneWidget);
    expect(find.byIcon(Icons.monitor_heart_rounded), findsWidgets);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    await tester.tap(find.text('NAS Down'));
    await tester.pumpAndSettle();
    expect(find.text('NAS Down'), findsOneWidget);
    expect(find.bySemanticsLabel('未读'), findsNothing);

    final container =
        ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    container.read(stacksProvider.notifier).state = [
      BoundDockerApp(
          stackName: 'NAS-Kuma',
          displayName: 'NAS Kuma',
          host: 'nas.example',
          port: 3001),
    ];
    await tester.pumpAndSettle();
    await tester.tap(find.text('NAS Down'));
    await tester.pumpAndSettle();
    final panel = tester.widget<InAppWebViewPage>(find.byType(InAppWebViewPage));
    expect(panel.url, 'http://nas.example:3001');
  });

  testWidgets('Connected built-in channel exposes a masked Kuma setup guide',
      (tester) async {
    const node = ServerNode(host: 'nas.example');
    final channel = parseRegisteredPushChannel({
      'enabled': true,
      'builtIn': true,
      'ntfyUrl': 'https://nas.example/ntfy',
      'wsUrl': 'wss://nas.example/ntfy/uptime-kuma/ws',
      'topics': ['uptime-kuma'],
      'token': 'subscriber',
      'publishToken': 'fixture-publisher',
    })!;
    final container = ProviderContainer(overrides: [
      authProvider.overrideWith(_PushTestAuth.new),
      pushSettingsProvider(node.id).overrideWith((ref) async =>
          (url: '', topics: ['uptime-kuma'], token: '', background: false)),
      registeredPushChannelProvider.overrideWith((ref) async => channel),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: PushSettingsPage())));
    await tester.pumpAndSettle();
    final guide = find.text('接入 Uptime Kuma（官方版）');
    expect(guide, findsNothing);
    container.read(ntfyTransportProvider.notifier).state = 'SSE';
    await tester.pumpAndSettle();
    await tester.tap(guide);
    await tester.pumpAndSettle();
    expect(find.text('https://nas.example/ntfy'), findsNWidgets(2));
    expect(find.text('Topic：uptime-kuma'), findsOneWidget);
    expect(find.textContaining('http://dockge:5001/ntfy'), findsOneWidget);
    expect(find.textContaining('fixture-publisher'), findsNothing);
    expect(find.textContaining('Access Token'), findsOneWidget);
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = jsonString(jsonMap(call.arguments)['text']);
      }
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final copy = find.byTooltip('复制发布令牌');
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(copied, channel.publishToken);
    expect(find.text('已复制发布令牌'), findsOneWidget);
  });

  testWidgets(
      'Notification filters, swipe actions, and module links work in Mock mode',
      (tester) async {
    _mobileViewport(tester);
    _reduceMotion(tester);
    await _loginDemo(tester);
    final badge = find.byKey(const ValueKey('host-notice-badge'));
    expect(tester.widget<Badge>(badge).isLabelVisible, isTrue);
    await _tapTab(tester, '通知');
    expect(find.text('今天'), findsOneWidget);
    expect(find.text('昨天'), findsOneWidget);
    expect(find.text('CPU 负载已恢复'), findsOneWidget);
    expect(find.text('沙海信标已获取'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, '系统'));
    await tester.pumpAndSettle();
    expect(find.text('沙海信标已获取'), findsNothing);
    final cpu = find.text('CPU 负载已恢复');
    await tester.drag(cpu, const Offset(-180, 0));
    await tester.pumpAndSettle();
    expect(find.text('标为已读'), findsOneWidget);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(cpu, findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, '巡影'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('沙海信标已获取'));
    await tester.pumpAndSettle();
    expect(find.text('搜索与获取'), findsOneWidget);
    await tester.tap(find.byTooltip('返回桌面'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全部已读'));
    await tester.pumpAndSettle();
    await _tapTab(tester, '桌面');
    expect(tester.widget<Badge>(badge).isLabelVisible, isFalse);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await _loginDemo(tester, resetPreferences: false);
    expect(tester.widget<Badge>(badge).isLabelVisible, isFalse);
    await _tapTab(tester, '通知');
    expect(cpu, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'System stats stop polling in the background and in inactive tabs',
      (tester) async {
    _reduceMotion(tester);
    final client = _CountingOverview();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    addTearDown(() => tester.binding
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed));

    Future<void> show({required bool visible}) => tester.pumpWidget(MaterialApp(
            home: Scaffold(
                body: HostSystemCard(
          node: ServerNode.demo,
          client: client,
          visible: visible,
          transport: 'Mock',
          syncError: null,
        ))));

    await show(visible: true);
    await tester.pump();
    expect(client.requests, 1);
    await tester.pump(const Duration(seconds: 3));
    expect(client.requests, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 9));
    expect(client.requests, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 3));
    expect(client.requests, 3);
    await show(visible: false);
    await tester.pump(const Duration(seconds: 6));
    expect(client.requests, 3);
    client.available = false;
    await show(visible: true);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('已连接'), findsOneWidget);
    expect(find.byType(SystemHistoryChart), findsNothing);
    await tester.pump(const Duration(seconds: 12));
    expect(client.requests, 4);
  });
}

class _CountingOverview extends NodeOverviewClient {
  int requests = 0;
  bool available = true;

  @override
  Future<SystemStats?> systemStats() async {
    requests++;
    return available
        ? const SystemStats(
            cpuPercent: 75,
            cpuCores: 8,
            loadAvg: 1.2,
            memoryPercent: 88,
            memoryUsedBytes: 88,
            memoryTotalBytes: 100,
            uptimeSeconds: 255)
        : null;
  }

  @override
  Future<List<HostNotice>?> notifications() async => null;

  @override
  Future<void> markRead(List<String> ids) async {}
}

void _mobileViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _loginDemo(WidgetTester tester,
    {bool resetPreferences = true, List<Override> overrides = const []}) async {
  if (resetPreferences) SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(
      ProviderScope(overrides: overrides, child: const DockDeskApp()));
  await tester.pumpAndSettle();
  final demo = find.text('进入 Mock 演示模式');
  await _reveal(tester, demo);
  await tester.tap(demo);
  await tester.pumpAndSettle();
}

void _reduceMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

Future<void> _tapTab(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(
      of: find.byType(OledNavigationBar), matching: find.bySemanticsLabel(label)));
  await tester.pumpAndSettle();
}

Future<void> _reveal(WidgetTester tester, Finder target) async {
  for (var attempt = 0;
      attempt < 6 && target.hitTestable().evaluate().isEmpty;
      attempt++) {
    await tester.dragFrom(const Offset(190, 650), const Offset(0, -330));
    await tester.pumpAndSettle();
  }
  expect(target.hitTestable(), findsWidgets);
}

void _scoutFlow() {
  testWidgets(
      'Scout has four tabs and supports acquisition and workspace switching',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    _reduceMotion(tester);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ProviderScope(child: DockDeskApp()));
    await tester.pumpAndSettle();
    final demo = find.text('进入 Mock 演示模式');
    await _reveal(tester, demo);
    await tester.tap(demo);
    await tester.pumpAndSettle();
    await tester.tap(find.text('巡影 Scout'));
    await tester.pumpAndSettle();
    expect(find.text('搜索与获取'), findsOneWidget);
    final dock = find.byType(OledNavigationBar);
    expect(
        tester
            .widget<OledNavigationBar>(dock)
            .destinations
            .map((item) => item.label),
        ['搜索', '媒体库', '活动', '通知']);
    expect(find.descendant(of: dock, matching: find.text('设置')), findsNothing);

    final query = find.byType(TextField).hitTestable();
    await tester.enterText(query, '潮汐');
    await tester.tap(find.byTooltip('提交搜索'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选季获取'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('第 2 季'));
    await tester.tap(find.text('确认获取'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('按关键词获取'));
    await tester.pumpAndSettle();
    expect(find.text('选择匹配作品'), findsOneWidget);
    await tester.tap(find.text('沙海信标').hitTestable().last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('AniList'));
    await tester.pumpAndSettle();
    expect(find.text('预定'), findsOneWidget);

    await _tapTab(tester, '媒体库');
    await tester.tap(find.text('有缺集'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('潮汐档案').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('作品详情'), findsOneWidget);
    expect(find.text('S01E07'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    final library = find.descendant(of: dock, matching: find.bySemanticsLabel('媒体库'));
    final activity = find.descendant(of: dock, matching: find.bySemanticsLabel('活动'));
    final drag = await tester.startGesture(tester.getCenter(library));
    await drag.moveTo(tester.getCenter(activity));
    await tester.pump();
    expect(tester.widget<OledNavigationBar>(dock).selectedIndex, 1);
    await drag.up();
    await tester.pumpAndSettle();
    expect(tester.widget<OledNavigationBar>(dock).selectedIndex, 2);
    expect(find.textContaining('正在校验'), findsOneWidget);
    await tester.tap(find.text('取消').hitTestable().first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消任务'));
    await tester.pumpAndSettle();
    await _tapTab(tester, '通知');
    expect(find.text('今天'), findsOneWidget);
    await tester.tap(find.text('全部标记已读'));
    await tester.pumpAndSettle();

    final switchDrive = find.byTooltip('切换网盘工作区');
    await tester.tap(switchDrive);
    await tester.pumpAndSettle();
    await tester.tap(find.text('夸克网盘').hitTestable().last);
    await tester.pumpAndSettle();
    await _tapTab(tester, '媒体库');
    expect(find.text('月台来信'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _PushTestAuth extends AuthController {
  @override
  ServerNode build() => const ServerNode(host: 'nas.example');
}
