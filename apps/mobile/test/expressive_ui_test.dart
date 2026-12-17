import 'package:dockdesk/core/theme/accent.dart';
import 'package:dockdesk/core/theme/app_theme.dart';
import 'package:dockdesk/core/widgets/spring_segmented_control.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('accent persists across containers and has contrast in both modes',
      () async {
    SharedPreferences.setMockInitialValues({});
    final first = ProviderContainer();
    expect(await first.read(accentProvider.future), Accent.blue);
    await first.read(accentProvider.notifier).select(Accent.amber);
    first.dispose();
    final restored = ProviderContainer();
    addTearDown(restored.dispose);
    expect(await restored.read(accentProvider.future), Accent.amber);
    for (final brightness in Brightness.values) {
      final primaries = <Color>{};
      for (final accent in Accent.values) {
        final theme = AppTheme.forAccent(brightness, accent);
        final scheme = theme.colorScheme;
        primaries.add(scheme.primary);
        final levels = [
          scheme.primary.computeLuminance(),
          scheme.onPrimary.computeLuminance()
        ]..sort();
        expect((levels.last + .05) / (levels.first + .05),
            greaterThanOrEqualTo(4.5));
        if (brightness == Brightness.dark) {
          expect(theme.scaffoldBackgroundColor, Colors.black);
        }
      }
      expect(primaries, hasLength(5));
    }
  });

  testWidgets('source selection slides, settles and has no checkmark',
      (tester) async {
    var selected = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: StatefulBuilder(
                builder: (_, update) => SpringSegmentedControl<int>(
                    value: selected,
                    options: const {0: 'TMDB', 1: 'AniList'},
                    onChanged: (value) => update(() => selected = value))))));
    final pill = find.descendant(
        of: find.byType(SlidingPill), matching: find.byType(DecoratedBox));
    final start = tester.getCenter(pill).dx;
    await tester.tap(find.text('AniList'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    final middle = tester.getCenter(pill).dx;
    await tester.pumpAndSettle();
    expect(selected, 1);
    expect(middle, greaterThan(start));
    expect(middle, lessThan(tester.getCenter(pill).dx));
    expect(find.byIcon(Icons.check), findsNothing);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
