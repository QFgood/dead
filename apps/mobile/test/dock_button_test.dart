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
          final size = wrapper.size!;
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
