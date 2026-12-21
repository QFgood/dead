import 'package:dockdesk/core/widgets/shell_motion.dart';
import 'package:dockdesk/core/widgets/tactile_card.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('fast drag skips press and a held card reuses its contents', (
    tester,
  ) async {
    var builds = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              TactileCard(
                onTap: () {},
                child: Builder(
                  builder: (_) {
                    builds++;
                    return const SizedBox(height: 200);
                  },
                ),
              ),
              const SizedBox(height: 1500),
            ],
          ),
        ),
      ),
    );
    double scale() => tester
        .widget<ScaleTransition>(
          find.descendant(
            of: find.byType(TactileCard),
            matching: find.byType(ScaleTransition),
          ),
        )
        .scale
        .value;
    final drag = await tester.startGesture(const Offset(100, 145));
    await drag.moveBy(const Offset(0, -45));
    await tester.pump(const Duration(milliseconds: 200));
    expect(scale(), 1);
    await drag.up();
    await tester.pumpAndSettle();
    final hold = await tester.startGesture(const Offset(100, 30));
    await tester.pump(const Duration(milliseconds: 110));
    await tester.pump(const Duration(milliseconds: 65));
    expect(scale(), closeTo(.97, .005));
    await hold.cancel();
    await tester.pumpAndSettle();
    expect(scale(), 1);
    expect(builds, 1);
  });

  testWidgets('tab fade isolates the selected page then detaches its ticker', (
    tester,
  ) async {
    Widget tabs(int index) => MaterialApp(
      home: FadeIndexedStack(
        index: index,
        children: const [Text('first'), Text('second')],
      ),
    );
    await tester.pumpWidget(tabs(0));
    await tester.pumpWidget(tabs(1));
    final transition = find
        .ancestor(
          of: find.text('second'),
          matching: find.byType(FadeTransition),
        )
        .first;
    FadeTransition fade() => tester.widget<FadeTransition>(transition);
    expect(fade().child, isA<RepaintBoundary>());
    await tester.pump(const Duration(milliseconds: 75));
    expect(fade().opacity.value, inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 75));
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(fade().opacity, isA<AlwaysStoppedAnimation<double>>());
    expect(fade().opacity.value, 1);
  });
}
