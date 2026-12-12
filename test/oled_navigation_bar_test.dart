import 'package:dockdesk/app.dart';
import 'package:dockdesk/core/theme/accent.dart';
import 'package:dockdesk/core/widgets/oled_navigation_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

void main() {
  for (final destinations in [
    OledNavigationBar.desktop,
    OledNavigationBar.scout,
  ]) {
    testWidgets(
      'Prism dock ${destinations.length} tabs follows theme and selection',
      (tester) async {
        int selected = 0;
        for (final brightness in Brightness.values) {
          for (final accent in Accent.values) {
            await tester.pumpWidget(
              MaterialApp(
                themeAnimationDuration: Duration.zero,
                theme: ThemeData(brightness: brightness),
                home: DockGlassTheme(
                  accent: accent,
                  child: prism.LiquidGlassHost(
                    enabled: true,
                    child: StatefulBuilder(
                      builder: (context, setState) => Scaffold(
                        extendBody: true,
                        bottomNavigationBar: OledNavigationBar(
                          selectedIndex: selected,
                          onDestinationSelected: (i) =>
                              setState(() => selected = i),
                          destinations: destinations,
                          unread: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            final dock = find.byType(prism.NavigationDock);
            final context = tester.element(dock);
            expect(prism.LiquidGlassScope.of(context), isTrue);
            final scheme = prism.ColorScheme.of(context);
            expect(scheme.brightness, brightness);
            expect(
              scheme.primary,
              prism.ColorScheme.fromSeed(
                seedColor: accent.seed,
                brightness: brightness,
              ).primary,
            );
            final target = (selected + 1) % destinations.length;
            await tester.tap(find.bySemanticsLabel(destinations[target].label));
            await tester.pumpAndSettle();
            expect(
              tester.widget<prism.NavigationDock>(dock).selectedIndex,
              target,
            );
          }
        }
      },
    );
  }
}
