import 'package:prism_ui/prism_ui.dart' as prism;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/accent.dart';
import 'core/theme/system_overlays.dart';
import 'features/auth/presentation/auth_controller.dart';
import 'features/desktop/presentation/widgets/ntfy_app_bridge.dart';

class DockDeskApp extends ConsumerWidget {
  const DockDeskApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final accent = ref.watch(accentProvider).valueOrNull ?? Accent.blue;
    return MaterialApp.router(
      title: 'DockDesk',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.forAccent(Brightness.light, accent),
      darkTheme: AppTheme.forAccent(Brightness.dark, accent),
      themeMode: ref.watch(themeModeProvider).valueOrNull ?? ThemeMode.dark,
      scrollBehavior: const _DockDeskScrollBehavior(),
      builder: (context, child) => DockGlassTheme(
        accent: accent,
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: dockDeskOverlays(Theme.of(context).brightness),
          child: NtfyAppBridge(router: router, child: child!),
        ),
      ),
      routerConfig: router,
    );
  }
}

class _DockDeskScrollBehavior extends MaterialScrollBehavior {
  const _DockDeskScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      getPlatform(context) == TargetPlatform.android
      ? const ClampingScrollPhysics(parent: AlwaysScrollableScrollPhysics())
      : const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    if (getPlatform(context) != TargetPlatform.android) {
      return super.buildOverscrollIndicator(context, child, details);
    }
    return StretchingOverscrollIndicator(
      axisDirection: details.direction,
      child: child,
    );
  }
}

class DockGlassTheme extends StatelessWidget {
  const DockGlassTheme({super.key, required this.accent, required this.child});
  final Accent accent;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return prism.LiquidGlassScope(
      enabled: true,
      quality: prism.LiquidGlassQuality.ultra,
      child: prism.Theme(
        data: prism.ThemeData(
          brightness: brightness,
          colorScheme: prism.ColorScheme.fromSeed(
            seedColor: accent.seed,
            brightness: brightness,
          ),
        ),
        child: prism.LiquidGlassHost(enabled: true, child: child),
      ),
    );
  }
}
