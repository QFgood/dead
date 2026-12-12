import 'package:dockdesk/core/theme/app_theme.dart';
import 'package:dockdesk/core/widgets/spring_segmented_control.dart';
import 'package:dockdesk/core/widgets/oled_navigation_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('active icon peaks at 90ms and returns to its resting size',
      (tester) async {
    await _showDock(tester, []);
    final icon = find.byIcon(Icons.notifications_none);
    double scale() => tester
        .widget<Transform>(
            find.ancestor(of: icon, matching: find.byType(Transform)).first)
        .transform
        .entry(0, 0);
    expect(scale(), 1);
    await tester.tap(find.text('通知'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(scale(), closeTo(1.14, .001));
    await tester.pumpAndSettle();
    expect(scale(), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('glow tracks both axes, previews tabs and fades after selection',
      (tester) async {
    final haptics = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments);
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    final selections = <int>[];
    await _showDock(tester, selections);
    final dock = find.byKey(const ValueKey('oled-dock-surface'));
    final glow = find.descendant(of: dock, matching: find.byType(CustomPaint));
    final bounds = tester.getRect(dock);
    expect(tester.widget<SlidingPill>(find.byType(SlidingPill)).index, 0);
    expect(glow, paintsNothing);
    expect(_labelColor(tester, '桌面'), AppTheme.dark.colorScheme.primary);
    expect(_labelColor(tester, '通知'), const Color(0xFF8E8E93));
    expect(
        IconTheme.of(tester.element(find.byIcon(Icons.notifications_none)))
            .color,
        const Color(0xFFD1D5DB));

    final drag =
        await tester.startGesture(bounds.topLeft + const Offset(64, 10));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(
        glow,
        paints
          ..translate(x: 64, y: 10)
          ..circle(x: 0, y: 0, radius: 64));

    final middleX = bounds.width / 2;
    await drag.moveTo(bounds.topLeft + Offset(middleX, 53));
    await tester.pump();
    expect(
        glow,
        paints
          ..translate(x: middleX, y: 53)
          ..circle(x: 0, y: 0, radius: 64));
    expect(_labelColor(tester, '通知'), AppTheme.dark.colorScheme.primary);
    expect(_labelColor(tester, '桌面'), const Color(0xFF8E8E93));
    expect(selections, isEmpty);

    await drag.moveTo(bounds.topRight + const Offset(15, -9));
    await tester.pump();
    expect(
        glow,
        paints
          ..translate(x: bounds.width, y: 0)
          ..circle(x: 0, y: 0, radius: 64));
    expect(_labelColor(tester, '设置'), AppTheme.dark.colorScheme.primary);
    expect(selections, isEmpty);
    expect(haptics, List.filled(2, 'HapticFeedbackType.selectionClick'));

    await drag.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(selections, [2]);
    expect(tester.widget<SlidingPill>(find.byType(SlidingPill)).index, 2);
    expect(
        glow,
        paints
          ..translate(x: bounds.width, y: 0)
          ..circle(x: 0, y: 0, radius: 64));
    await tester.pump(const Duration(milliseconds: 121));
    expect(glow, paintsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('cancel restores selection and a subsequent tap selects once',
      (tester) async {
    final selections = <int>[];
    await _showDock(tester, selections);
    final dock = find.byKey(const ValueKey('oled-dock-surface'));
    final glow = find.descendant(of: dock, matching: find.byType(CustomPaint));
    final touch = await tester.startGesture(tester.getCenter(find.text('通知')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(glow, paintsExactlyCountTimes(#drawCircle, 1));
    expect(_labelColor(tester, '通知'), AppTheme.dark.colorScheme.primary);

    await touch.cancel();
    await tester.pump();
    expect(_labelColor(tester, '桌面'), AppTheme.dark.colorScheme.primary);
    expect(selections, isEmpty);
    expect(glow, paintsExactlyCountTimes(#drawCircle, 1));
    await tester.pump(const Duration(milliseconds: 221));
    expect(glow, paintsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.tap(find.text('通知'));
    await tester.pumpAndSettle();
    expect(selections, [1]);
    expect(_labelColor(tester, '通知'), AppTheme.dark.colorScheme.primary);
    expect(glow, paintsNothing);
  });
}

Color? _labelColor(WidgetTester tester, String label) =>
    tester.widget<Text>(find.text(label)).style?.color;

Future<void> _showDock(WidgetTester tester, List<int> selections) async {
  var selected = 0;
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark,
    home: StatefulBuilder(
      builder: (context, setState) => Scaffold(
        bottomNavigationBar: OledNavigationBar(
          selectedIndex: selected,
          onDestinationSelected: (index) => setState(() {
            selected = index;
            selections.add(index);
          }),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), label: '桌面'),
            NavigationDestination(
                icon: Icon(Icons.notifications_none), label: '通知'),
            NavigationDestination(
                icon: Icon(Icons.settings_outlined), label: '设置'),
          ],
        ),
      ),
    ),
  ));
}
