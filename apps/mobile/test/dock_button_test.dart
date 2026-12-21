import 'package:dockdesk/app.dart';
import 'package:dockdesk/core/theme/accent.dart';
import 'package:dockdesk/core/theme/app_theme.dart';
import 'package:dockdesk/core/widgets/app_widgets.dart';
import 'package:dockdesk/core/widgets/dock_button.dart';
import 'package:dockdesk/core/widgets/spring_segmented_control.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

void main() {
  testWidgets(
    'glass glow follows the contact with reduced motion and busy CTA cannot activate',
    (tester) async {
      var calls = 0;
      Widget app(bool busy) => MaterialApp(
        home: DockGlassTheme(
          accent: Accent.blue,
          child: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: DockPrimaryButton(
                loading: busy,
                onPressed: () => calls++,
                child: const Text('确认更新'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(app(false));
      final button = find.byType(DockPrimaryButton);
      const contact = Offset(28, 22);
      final finger = await tester.startGesture(
        tester.getTopLeft(button) + contact,
      );
      await tester.pump();
      final pane = find.byType(prism.LiquidGlass);
      expect(tester.widget<prism.LiquidGlass>(pane).glow?.center, contact);
      await finger.up();
      await tester.pump();
      expect(tester.widget<prism.LiquidGlass>(pane).glow?.strength, 0);
      await tester.pumpWidget(app(true));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(button);
      expect(calls, 1);
      await tester.pumpWidget(app(false));
      await tester.pumpAndSettle();
      expect(find.text('确认更新'), findsOneWidget);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      '40dp single rims, symmetric app bar and plain inline icons: $brightness',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        var taps = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.forAccent(brightness, Accent.blue),
            home: DockGlassTheme(
              accent: Accent.blue,
              child: Builder(
                builder: (context) => Scaffold(
                  appBar: AppBar(
                    leading: dockBackAction(context, tooltip: '返回桌面'),
                    actions: [
                      DockIconSurface(
                        filled: true,
                        child: PopupMenuButton<String>(
                          padding: EdgeInsets.zero,
                          style: AppBarAction.styleOf(context),
                          icon: const Icon(Icons.cloud_outlined),
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                              value: 'one',
                              child: Text('工作区'),
                            ),
                          ],
                        ),
                      ),
                      AppBarAction(
                        tooltip: '地球',
                        icon: const Icon(Icons.public),
                        onPressed: () => taps++,
                      ),
                    ],
                  ),
                  body: Column(
                    children: [
                      TextField(
                        decoration: InputDecoration(
                          suffixIcon: DockIconButton(
                            icon: const Icon(Icons.arrow_forward),
                            onPressed: () {},
                          ),
                        ),
                      ),
                      DockChip(label: const Text('最近搜索'), onPressed: () {}),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final panes = find.byType(prism.LiquidGlass);
        expect(panes, findsNWidgets(3));
        Rect paneFor(IconData icon) => tester.getRect(
          find.ancestor(of: find.byIcon(icon), matching: panes),
        );
        final back = tester.getRect(
          find.ancestor(of: find.byType(BackButtonIcon), matching: panes),
        );
        final globe = paneFor(Icons.public);
        final menu = paneFor(Icons.cloud_outlined);
        for (final rect in [back, menu, globe]) {
          expect(rect.size, const Size.square(40));
          expect(rect.center.dy, globe.center.dy);
        }
        expect(back.left, 12);
        expect(320 - globe.right, 12);
        final buttons = find.byType(IconButton);
        expect(buttons, findsNWidgets(4));
        for (final element in buttons.evaluate()) {
          final style = (element.widget as IconButton).style!;
          expect(element.size, const Size.square(40));
          expect(style.tapTargetSize, MaterialTapTargetSize.shrinkWrap);
          expect(style.visualDensity, VisualDensity.compact);
          expect(style.side!.resolve({}), BorderSide.none);
          expect(style.backgroundColor!.resolve({}), Colors.transparent);
          final surface = element
              .findAncestorWidgetOfExactType<SpringPressWrapper>()!;
          expect(surface.rim, isFalse);
        }
        expect(
          find.descendant(of: find.byType(TextField), matching: panes),
          findsNothing,
        );
        final chip = tester.widget<ActionChip>(find.byType(ActionChip));
        expect(chip.side!.color.a, lessThanOrEqualTo(.06));
        // The transparent 2dp margin belongs to the button, too.
        await tester.tapAt(globe.centerRight + const Offset(1, 0));
        await tester.pumpAndSettle();
        expect(taps, 1);
        await tester.tapAt(menu.center);
        await tester.pumpAndSettle();
        expect(find.text('工作区'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Dock controls: $brightness, narrow screen and glass budget', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final accent in Accent.values) {
        await tester.pumpWidget(
          MaterialApp(
            themeAnimationDuration: Duration.zero,
            theme: AppTheme.forAccent(brightness, accent),
            home: DockGlassTheme(
              accent: accent,
              child: Scaffold(
                appBar: AppBar(
                  actions: [
                    AppBarAction(
                      tooltip: '同步',
                      onPressed: () {},
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
                body: Column(
                  children: [
                    DockPrimaryButton(
                      onPressed: () {},
                      child: const Text('一键检查并自动更新'),
                    ),
                    DockSecondaryButton(
                      onPressed: () {},
                      child: const Text('重试'),
                    ),
                    DockTextButton(onPressed: () {}, child: const Text('取消')),
                    DockChip(onPressed: () {}, label: const Text('最近')),
                    SpringSegmentedControl(
                      options: const {
                        0: '全部',
                        1: '已完结',
                        2: '追更中',
                        3: '有缺集',
                        4: '已预约',
                      },
                      value: 0,
                      onChanged: (_) {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(prism.LiquidGlassHost), findsOneWidget);
        expect(find.byType(prism.LiquidGlass), findsNWidgets(2));
        for (final wrapper in find.byType(SpringPressWrapper).evaluate()) {
          final target = wrapper
              .findAncestorWidgetOfExactType<DockIconSurface>();
          final size = target == null
              ? wrapper.size!
              : tester.getSize(find.byWidget(target));
          expect(size.height, greaterThanOrEqualTo(44));
          expect(size.width, greaterThanOrEqualTo(44));
        }
        final button = tester.widget<FilledButton>(find.byType(FilledButton));
        final fg = button.style!.foregroundColor!.resolve({})!;
        final bg = button.style!.backgroundColor!.resolve({})!;
        final backdrop = brightness == Brightness.dark
            ? Colors.black
            : Colors.white;
        final a = fg.computeLuminance() + .05;
        final b = Color.alphaBlend(bg, backdrop).computeLuminance() + .05;
        expect(
          a > b ? a / b : b / a,
          greaterThanOrEqualTo(4.5),
          reason: accent.name,
        );
      }
    });
  }

  testWidgets(
    'press, cancellation, haptics, reduced motion and disabled state',
    (tester) async {
      final impacts = <Object?>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          impacts.add(call.arguments);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      int calls = 0;
      Widget button({bool reduce = false, bool enabled = true}) => MaterialApp(
        home: Scaffold(
          body: MediaQuery(
            data: MediaQueryData(disableAnimations: reduce),
            child: DockTextButton(
              destructive: reduce,
              onPressed: enabled ? () => calls++ : null,
              child: const Text('确认'),
            ),
          ),
        ),
      );
      final target = find.byType(DockTextButton);
      double scale() => tester
          .widget<ScaleTransition>(
            find.descendant(of: target, matching: find.byType(ScaleTransition)),
          )
          .scale
          .value;
      await tester.pumpWidget(button());
      final gesture = await tester.startGesture(tester.getCenter(target));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      expect(scale(), inInclusiveRange(.955, .97));
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(scale(), 1);
      expect(calls, 0);
      await tester.tap(target);
      await tester.pumpAndSettle();
      await tester.pumpWidget(button(reduce: true));
      final held = await tester.startGesture(tester.getCenter(target));
      await tester.pump(const Duration(milliseconds: 100));
      expect(scale(), 1);
      await held.up();
      await tester.pumpAndSettle();
      await tester.pumpWidget(button(enabled: false));
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(impacts, [
        'HapticFeedbackType.lightImpact',
        'HapticFeedbackType.mediumImpact',
      ]);
      expect(tester.binding.transientCallbackCount, 0);
    },
  );
}
