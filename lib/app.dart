import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/system_overlays.dart';
import 'core/widgets/ambient_glass_background.dart';
import 'features/auth/presentation/auth_controller.dart';
import 'features/desktop/presentation/widgets/ntfy_app_bridge.dart';

class DockDeskApp extends ConsumerWidget {
  const DockDeskApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    return MaterialApp.router(
      title: 'DockDesk',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ref.watch(themeModeProvider).valueOrNull ?? ThemeMode.system,
      scrollBehavior: const _DockDeskScrollBehavior(),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: dockDeskOverlays(Theme.of(context).brightness),
        child: AmbientGlassBackground(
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
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
}
