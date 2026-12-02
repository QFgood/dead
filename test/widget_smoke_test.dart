import 'package:dockdesk/app.dart';
import 'package:dockdesk/core/widgets/glass_navigation_bar.dart';
import 'package:dockdesk/core/widgets/service_icon_resolver.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  _scoutFlow();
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
    final glass = find.byType(GlassNavigationBar);
    expect(tester.getRect(glass).bottom, 844);
    final navigationButtons = find.descendant(
      of: glass,
      matching: find.byType(InkWell),
    );
    expect(tester.getRect(navigationButtons.first).bottom, 820);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Mock login opens the desktop, theme settings and a web panel',
      (tester) async {
    _reduceMotion(tester);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ProviderScope(child: DockDeskApp()));
    final demo = find.text('进入 Mock 演示模式');
    await tester.scrollUntilVisible(demo, 200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(demo);
    await tester.pumpAndSettle();
    expect(find.text('巡影 Scout'), findsOneWidget);
    expect(find.text('其他 Docker 服务 (5)'), findsOneWidget);
    expect(find.text('mediary-scout'), findsNothing);
    final address = tester.widget<Text>(find.text('192.168.1.10:5001'));
    expect(address.maxLines, 1);
    expect(address.overflow, TextOverflow.ellipsis);
    expect(
        find.byWidgetPredicate((widget) =>
            widget is ServiceIcon && widget.style.icon == Icons.cloud_rounded),
        findsOneWidget);

    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark);
    await tester.tap(find.text('桌面'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('其他 Docker 服务 (5)'), const Offset(0, -210));
    await tester.pumpAndSettle();
    await tester.tap(find.text('alist'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('应用内打开 Web 面板'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('应用内打开 Web 面板'));
    await tester.pumpAndSettle();
    expect(find.text('模拟 Web 面板'), findsOneWidget);
  });
}

void _reduceMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

Future<void> _tapTab(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(
      of: find.byType(GlassNavigationBar), matching: find.text(label)));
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
      'Scout Mock covers the five tabs, media acquisition and drive binding',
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

    await _tapTab(tester, '活动');
    expect(find.textContaining('正在校验'), findsOneWidget);
    await tester.tap(find.text('取消').hitTestable().first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消任务'));
    await tester.pumpAndSettle();
    await _tapTab(tester, '动态');
    expect(find.text('今天'), findsOneWidget);
    await tester.tap(find.text('全部标记已读'));
    await tester.pumpAndSettle();

    await _tapTab(tester, '设置');
    final addDrive = find.text('扫码添加网盘');
    await _reveal(tester, addDrive);
    await tester.tap(addDrive);
    await tester.pumpAndSettle();
    await tester.tap(find.text('123 网盘'));
    await tester.pumpAndSettle();
    expect(find.text('绑定123 网盘'), findsOneWidget);
    await tester.tap(find.text('模拟扫码'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('模拟确认'));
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
