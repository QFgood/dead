import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/app_update_controller.dart';
import 'app_update_dialog.dart';

class StartupAppUpdate extends ConsumerStatefulWidget {
  const StartupAppUpdate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<StartupAppUpdate> createState() => _StartupAppUpdateState();
}

class _StartupAppUpdateState extends ConsumerState<StartupAppUpdate>
    with WidgetsBindingObserver {
  Timer? _delay;
  AvailableAppUpdate? _pending;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _delay = Timer(const Duration(milliseconds: 1500), _check);
    });
  }

  Future<void> _check() async {
    final update = await ref
        .read(appUpdateControllerProvider.notifier)
        .checkAutomatically();
    if (!mounted) return;
    _pending = update;
    await _present();
  }

  Future<void> _present() async {
    final update = _pending;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (update == null ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed)) {
      return;
    }
    _pending = null;
    if (ref.read(autoUpdateEnabledProvider).valueOrNull != true) return;
    await showAppUpdate(context, ref, update, automatic: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_present());
  }

  @override
  void dispose() {
    _delay?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
