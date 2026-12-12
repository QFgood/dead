import 'dart:ui' show SemanticsAction, SemanticsFlag;
import 'package:dockdesk/core/theme/app_theme.dart';
import 'package:dockdesk/core/widgets/oled_navigation_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('dock theme dark=$dark, accessible taps and selection',
        (tester) async {
      final selections = <int>[];
      await _showDock(tester, selections, dark: dark);
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.bySemanticsLabel('通知'), findsOneWidget);
      final selected = tester.getSemantics(find.bySemanticsLabel('桌面'));
      expect(selected.hasFlag(SemanticsFlag.isSelected), isTrue);
      expect(
          selected.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      await tester.tap(find.text('通知'));
      await tester.pumpAndSettle();
      expect(selections, [1]);
      expect(
          tester
              .getSemantics(find.bySemanticsLabel('通知'))
              .hasFlag(SemanticsFlag.isSelected),
          isTrue);
      final primary =
          (dark ? AppTheme.dark : AppTheme.light).colorScheme.primary;
      expect(
          tester
              .widgetList<RichText>(find.byType(RichText))
              .any((label) => label.text.style?.color == primary),
          isTrue);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  }

  testWidgets('short fling projects to adjacent slot but slow motion does not',
      (tester) async {
    final selections = <int>[];
    await _showDock(tester, selections);
    for (final ms in [50, 10]) {
      final drag = await tester.startGesture(tester.getCenter(find.text('桌面')));
      for (var i = 1; i <= 5; i++) {
        await drag.moveBy(const Offset(16, 0),
            timeStamp: Duration(milliseconds: i * ms));
        await tester.pump(Duration(milliseconds: ms));
      }
      await drag.up(timeStamp: Duration(milliseconds: 5 * ms + 1));
      await tester.pumpAndSettle();
      expect(selections, ms == 50 ? isEmpty : equals([1]));
    }
  });

  testWidgets('rubber band bounds overscroll and returns to rest',
      (tester) async {
    final selections = <int>[];
    await _showDock(tester, selections);
    final size =
        tester.getSize(find.byKey(const ValueKey('oled-dock-surface')));
    Rect bounds() => tester
        .widgetList<ClipPath>(find.byType(ClipPath))
        .last
        .clipper!
        .getClip(size)
        .getBounds();
    final rest = bounds();
    final drag = await tester.startGesture(tester.getCenter(find.text('桌面')));
    await drag.moveBy(const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(rest.center.dx - bounds().center.dx,
        inExclusiveRange(0, size.width * .05));
    await drag.up();
    await tester.pumpAndSettle();
    expect(bounds(), rest);
    expect(selections, isEmpty);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('lens follows the finger, cancels and snaps on release',
      (tester) async {
    final selections = <int>[];
    final clicks = <Object?>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') clicks.add(call.arguments);
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _showDock(tester, selections);
    final dock = find.byKey(const ValueKey('oled-dock-surface'));
    final size = tester.getSize(dock);
    Rect lens() {
      final clip = tester
          .widgetList<ClipPath>(find.descendant(
              of: find.byType(OledNavigationBar),
              matching: find.byType(ClipPath)))
          .last;
      return clip.clipper!.getClip(size).getBounds();
    }

    final rest = lens();
    final drag = await tester.startGesture(tester.getCenter(find.text('桌面')));
    await drag.moveTo(tester.getTopLeft(dock) + Offset(size.width * .4, 32));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(lens().center.dx, inExclusiveRange(rest.center.dx, size.width * .4));
    await tester.pumpAndSettle();
    expect(lens().center.dx, closeTo(size.width * .4, .01));
    expect(lens().width, greaterThan(rest.width));
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(
        tester
            .widget<CustomPaint>(find.byKey(const ValueKey("dock-lens")))
            .painter,
        isNotNull);
    expect(lens().top, closeTo(-7, .01));
    expect(selections, isEmpty);
    await drag.moveTo(tester.getCenter(find.text('设置')));
    await tester.pump();
    expect(clicks, List.filled(2, 'HapticFeedbackType.selectionClick'));
    await drag.cancel();
    await tester.pumpAndSettle();
    expect(lens(), rest);
    expect(selections, isEmpty);
    final second = await tester.startGesture(tester.getCenter(find.text('桌面')));
    await second.moveTo(tester.getTopLeft(dock) + Offset(size.width * .72, 32));
    await second.up();
    await tester.pumpAndSettle();
    expect(selections, [2]);
    expect(lens().center.dx, closeTo(size.width * 5 / 6, .01));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}

Future<void> _showDock(WidgetTester tester, List<int> selections,
    {bool dark = true}) async {
  var selected = 0;
  await tester.pumpWidget(MaterialApp(
    theme: dark ? AppTheme.dark : AppTheme.light,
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
