import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/app_widgets.dart';
import '../../../../core/widgets/tactile_card.dart';
import '../../data/app_update.dart';
import '../../data/app_update_controller.dart';
import 'app_update_dialog.dart';

class AppUpdateTile extends ConsumerStatefulWidget {
  const AppUpdateTile({super.key});

  @override
  ConsumerState<AppUpdateTile> createState() => _AppUpdateTileState();
}

class _AppUpdateTileState extends ConsumerState<AppUpdateTile> {
  bool _checking = false;
  bool _savingPreference = false;

  Future<void> _check() async {
    setState(() => _checking = true);
    try {
      final update =
          await ref.read(appUpdateControllerProvider.notifier).check();
      if (!mounted) return;
      setState(() => _checking = false);
      if (update == null) {
        showMessage(context, '当前已是最新版本');
        return;
      }
      await showAppUpdate(context, ref, update, automatic: false);
    } catch (error) {
      if (mounted) showMessage(context, appUpdateErrorDetails(error));
    } finally {
      if (mounted && _checking) setState(() => _checking = false);
    }
  }

  Future<void> _setAutoUpdate(bool enabled) async {
    setState(() => _savingPreference = true);
    try {
      await ref.read(autoUpdateEnabledProvider.notifier).setEnabled(enabled);
    } catch (error) {
      if (mounted) showFailure(context, error);
    } finally {
      if (mounted) setState(() => _savingPreference = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final version = ref.watch(appVersionProvider).valueOrNull;
    final hasUpdate = ref.watch(appUpdateControllerProvider) != null;
    final automatic = ref.watch(autoUpdateEnabledProvider);
    return Column(children: [
      TactileCard(
        onTap: version == null || _checking ? null : _check,
        child: ListTile(
          leading: Badge(
            isLabelVisible: hasUpdate,
            smallSize: 7,
            backgroundColor: const Color(0xFFEF4444),
            child: Icon(Icons.system_update_outlined,
                semanticLabel: hasUpdate ? '有新版本' : null),
          ),
          title: const Text('检查更新'),
          subtitle: Text(version == null ? '当前版本不可用' : '当前版本 v$version'),
          trailing: _checking
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const ListEndBadge.chevron(),
        ),
      ),
      const SizedBox(height: 12),
      TactileCard(
        child: SwitchListTile(
          title: const Text('启动时自动检查更新'),
          value: automatic.valueOrNull ?? true,
          onChanged:
              automatic.hasValue && !_savingPreference ? _setAutoUpdate : null,
        ),
      ),
    ]);
  }
}
