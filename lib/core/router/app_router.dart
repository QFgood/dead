import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/auth_controller.dart';
import '../../features/auth/presentation/login_page.dart';
import '../../features/desktop/presentation/desktop_shell_page.dart';
import '../../features/generic_docker/presentation/generic_docker_page.dart';
import '../module/app_module_registry.dart';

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
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      GoRoute(
          path: '/desktop',
          builder: (context, state) => const DesktopShellPage(),
          routes: [
            GoRoute(
                path: 'app/:stack',
                builder: (context, state) =>
                    _ModuleRoute(stack: state.pathParameters['stack']!)),
          ]),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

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
    return module?.buildEntryPage(context, app) ?? GenericDockerPage(app: app);
  }
}
