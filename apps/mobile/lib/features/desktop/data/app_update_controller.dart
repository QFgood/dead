import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:pub_semver/pub_semver.dart';

import '../../../core/network/network_exceptions.dart';
import '../../../core/storage/prefs_store.dart';
import '../../auth/presentation/auth_controller.dart';
import 'app_update.dart';

final appUpdateClientProvider = Provider((ref) {
  final client = AppUpdateClient();
  ref.onDispose(client.close);
  return client;
});

final dockgeUpdateRelayProvider = Provider<AppUpdateRelay?>((ref) {
  final node = ref.watch(authProvider);
  final session = ref.watch(nodeSessionTokenProvider);
  if (node == null ||
      node.isMock ||
      session == null ||
      session.nodeId != node.id ||
      session.token.isEmpty) {
    return null;
  }
  final base = webUri(node.baseUrl);
  return base == null ? null : (base: base, token: session.token);
});

final appVersionProvider = FutureProvider<Version>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return releaseVersion(info.version) ??
      (throw const NetworkException('无法识别当前 App 版本。'));
});

final autoUpdateEnabledProvider =
    AsyncNotifierProvider<AutoUpdatePreference, bool>(AutoUpdatePreference.new);

class AutoUpdatePreference extends AsyncNotifier<bool> {
  static const _key = 'auto_check_app_updates';

  @override
  Future<bool> build() async =>
      await ref.watch(prefsStoreProvider).read(_key) != 'false';

  Future<void> setEnabled(bool enabled) async {
    final previous = state;
    state = AsyncData(enabled);
    try {
      await ref.read(prefsStoreProvider).write(_key, '$enabled');
    } catch (_) {
      state = previous;
      rethrow;
    }
  }
}

typedef AvailableAppUpdate = ({Version installed, AppRelease release});

final appUpdateControllerProvider =
    NotifierProvider<AppUpdateController, AppRelease?>(AppUpdateController.new);

class AppUpdateController extends Notifier<AppRelease?> {
  static const _skippedKey = 'skipped_app_update_version';

  bool _automaticAttempted = false;
  bool _dialogOpen = false;
  Version? _lastPresentedVersion;
  Future<AvailableAppUpdate?>? _checking;

  @override
  AppRelease? build() => null;

  Future<AvailableAppUpdate?> checkAutomatically() async {
    if (_automaticAttempted) return null;
    _automaticAttempted = true;
    try {
      if (!await ref.read(autoUpdateEnabledProvider.future)) return null;
      final update = await check();
      final skipped = releaseVersion(
          await ref.read(prefsStoreProvider).read(_skippedKey) ?? '');
      if (update != null &&
          (skipped == null || update.release.version > skipped)) {
        return update;
      }
    } catch (_) {
      // Startup checks never interrupt normal app usage.
    }
    return null;
  }

  Future<AvailableAppUpdate?> check() =>
      _checking ??= _fetchUpdate().whenComplete(() => _checking = null);

  Future<AvailableAppUpdate?> _fetchUpdate() async {
    final installed = await ref.read(appVersionProvider.future);
    var relay = ref.read(dockgeUpdateRelayProvider);
    final node = ref.read(authProvider);
    if (relay == null &&
        node != null &&
        !node.isMock &&
        ref.read(restoreSessionProvider).isLoading) {
      await ref.read(restoreSessionProvider.future);
      relay = ref.read(dockgeUpdateRelayProvider);
    }
    final release =
        await ref.read(appUpdateClientProvider).latestWithRelay(relay);
    state = release.isNewerThan(installed) ? release : null;
    return state == null ? null : (installed: installed, release: release);
  }

  Future<void> skip(Version version) =>
      ref.read(prefsStoreProvider).write(_skippedKey, version.toString());

  Future<void> present(AvailableAppUpdate update,
      {required bool automatic, required Future<void> Function() show}) async {
    final version = update.release.version;
    if (_dialogOpen || (automatic && _lastPresentedVersion == version)) return;
    _dialogOpen = true;
    _lastPresentedVersion = version;
    try {
      await show();
    } finally {
      _dialogOpen = false;
    }
  }
}
