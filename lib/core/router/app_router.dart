import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/auth_controller.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/desktop/presentation/desktop_shell_page.dart';
import '../module/app_module_registry.dart';
import '../module/bound_docker_app.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: '/login',
    redirect: (context, state) {
      if (state.uri.path == '/') return '/login';
      if (state.uri.path.startsWith('/desktop') &&
          ref.read(authProvider) == null) {
        return '/login';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) =>
            CupertinoPage<void>(key: state.pageKey, child: const LoginPage()),
      ),
      GoRoute(
          path: '/desktop',
          builder: (context, state) => const DesktopShellPage(),
          routes: [
            GoRoute(
                path: 'app/:stack',
                pageBuilder: (context, state) {
                  final stack = state.pathParameters['stack']!;
                  final app = _findStack(ref, stack);
                  final native = ref
                          .read(appModuleRegistryProvider)
                          .byId(app?.matchedModuleId) !=
                      null;
                  final page = _ModuleRoute(stack: stack);
                  if (!native) {
                    return CupertinoPage<void>(key: state.pageKey, child: page);
                  }
                  final reduceMotion = MediaQuery.disableAnimationsOf(context);
                  final duration = reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 260);
                  return CustomTransitionPage<void>(
                    key: state.pageKey,
                    transitionDuration: duration,
                    reverseTransitionDuration: duration,
                    child: page,
                    transitionsBuilder:
                        (context, animation, secondaryAnimation, child) {
                      if (reduceMotion) return child;
                      final eased = animation
                          .drive(CurveTween(curve: Curves.easeOutCubic));
                      return FadeTransition(
                        opacity: eased,
                        child: ScaleTransition(
                          scale: eased.drive(Tween(begin: .96, end: 1.0)),
                          child: child,
                        ),
                      );
                    },
                  );
                }),
          ]),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

BoundDockerApp? _findStack(Ref ref, String stack) =>
    ref.read(stacksProvider).where((app) => app.stackName == stack).firstOrNull;

class _ModuleRoute extends ConsumerWidget {
  const _ModuleRoute({required this.stack});
  final String stack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref
        .watch(stacksProvider)
        .where((app) => app.stackName == stack)
        .firstOrNull;
    if (app == null) {
      return Scaffold(
          appBar: AppBar(), body: const Center(child: Text('找不到该应用')));
    }
    final module =
        ref.watch(appModuleRegistryProvider).byId(app.matchedModuleId);
    return module?.buildEntryPage(context, app) ??
        Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('此 Stack 未绑定原生应用')));
  }
}
