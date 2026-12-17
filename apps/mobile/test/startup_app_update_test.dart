import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dockdesk/core/storage/prefs_store.dart';
import 'package:dockdesk/features/desktop/data/app_update.dart';
import 'package:dockdesk/features/desktop/data/app_update_controller.dart';
import 'package:dockdesk/features/desktop/presentation/widgets/app_update_tile.dart';
import 'package:dockdesk/features/desktop/presentation/widgets/startup_app_update.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('skip survives restart and a higher version can prompt again', () async {
    final initial = ProviderContainer(overrides: _overrides(_Client('0.1.10')));
    final first = initial.read(appUpdateControllerProvider.notifier);
    final update = await first.checkAutomatically();
    expect(update?.release.version, releaseVersion('0.1.10'));
    await first.skip(update!.release.version);
    initial.dispose();

    final same = ProviderContainer(overrides: _overrides(_Client('0.1.10')));
    addTearDown(same.dispose);
    final second = same.read(appUpdateControllerProvider.notifier);
    expect(await second.checkAutomatically(), isNull);
    expect(same.read(appUpdateControllerProvider)?.version,
        releaseVersion('0.1.10'));
    expect((await second.check())?.release.version, releaseVersion('0.1.10'));

    final newRelease =
        ProviderContainer(overrides: _overrides(_Client('0.1.11')));
    addTearDown(newRelease.dispose);
    expect(
      (await newRelease
              .read(appUpdateControllerProvider.notifier)
              .checkAutomatically())
          ?.release
          .version,
      releaseVersion('0.1.11'),
    );
  });

  test('automatic preference is on by default and persists when disabled',
      () async {
    final first = ProviderContainer();
    expect(await first.read(autoUpdateEnabledProvider.future), isTrue);
    await first.read(autoUpdateEnabledProvider.notifier).setEnabled(false);
    first.dispose();

    final client = _Client('0.1.10');
    final second = ProviderContainer(overrides: _overrides(client));
    addTearDown(second.dispose);
    expect(await second.read(autoUpdateEnabledProvider.future), isFalse);
    final controller = second.read(appUpdateControllerProvider.notifier);
    expect(await controller.checkAutomatically(), isNull);
    expect(client.requests, 0);
    expect(await controller.check(), isNotNull);
    expect(client.requests, 1);
  });

  testWidgets(
      'startup delays once, then presents versions and leaves an update dot',
      (tester) async {
    final client = _Client('0.1.10');
    await _show(tester, client);

    await tester.pump(const Duration(milliseconds: 1499));
    expect(client.requests, 0);
    expect(find.text('发现新版本'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(client.requests, 1);
    expect(find.text('发现新版本'), findsOneWidget);
    expect(find.text('v0.1.9'), findsOneWidget);
    expect(find.text('v0.1.10'), findsOneWidget);
    expect(find.text('通知图标修复'), findsOneWidget);

    await tester.tap(find.text('稍后再说'));
    await tester.pumpAndSettle();
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);
    final lifecycle = tester.binding;
    lifecycle.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    lifecycle.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('发现新版本'), findsNothing);
    expect(client.requests, 1);
  });

  testWidgets(
      'skipped version does not auto-prompt and manual check still opens',
      (tester) async {
    await PrefsStore().write('skipped_app_update_version', '0.1.10');
    final client = _Client('0.1.10');
    await _show(tester, client);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
    expect(client.requests, 1);
    expect(find.text('发现新版本'), findsNothing);

    await tester.tap(find.text('检查更新'));
    await tester.pumpAndSettle();
    expect(client.requests, 2);
    expect(find.text('发现新版本'), findsOneWidget);
  });

  testWidgets('timeout is silent and does not retry on resume', (tester) async {
    final client = _Client('0.1.10', error: TimeoutException('offline'));
    await _show(tester, client);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
    expect(client.requests, 1);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 2));
    expect(client.requests, 1);
  });

  testWidgets('update dialog explains why Dockge fell back to GitHub',
      (tester) async {
    final client =
        _Client('0.1.10', relayFallbackReason: 'HTTP 404，请更新 Dockge');
    await _show(tester, client);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
    expect(find.text('Dockge 中转不可用（HTTP 404，请更新 Dockge），已自动回退 GitHub 直连'),
        findsOneWidget);
  });

  testWidgets('already current is silent', (tester) async {
    final client = _Client('0.1.9');
    await _show(tester, client);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
    expect(client.requests, 1);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
  });

  testWidgets(
      'immediate update shows download progress and opens the installer',
      (tester) async {
    final client =
        _Client('0.1.10', notes: List.filled(30, '通知图标修复与后台常驻改进').join('\n'));
    await _show(tester, client);
    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('立即更新'));
    await tester.pump();
    expect(find.text('已下载 50%'), findsOneWidget);
    client.downloaded.complete(File('/tmp/dockdesk-test.apk'));
    await tester.pumpAndSettle();
    expect(client.installs, 1);
    expect(find.byType(AlertDialog), findsNothing);
  });
}

List<Override> _overrides(_Client client) => [
      appUpdateClientProvider.overrideWithValue(client),
      appVersionProvider.overrideWith((ref) async => releaseVersion('0.1.9')!),
    ];

Future<void> _show(WidgetTester tester, _Client client) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpWidget(ProviderScope(
    overrides: _overrides(client),
    child: const MaterialApp(
        home: Scaffold(
      body: StartupAppUpdate(child: AppUpdateTile()),
    )),
  ));
  await tester.pump();
}

class _Client extends AppUpdateClient {
  _Client(this.version,
      {this.error, this.notes = '通知图标修复', this.relayFallbackReason});

  final String version, notes;
  final String? relayFallbackReason;
  final Object? error;
  final downloaded = Completer<File>();
  int requests = 0;
  int installs = 0;

  @override
  Future<AppRelease> latest() async {
    requests++;
    if (error != null) throw error!;
    return AppRelease(
      version: releaseVersion(version)!,
      notes: notes,
      relayFallbackReason: relayFallbackReason,
      universal: Uri.https('github.com', '/dockdesk.apk'),
    );
  }

  @override
  Future<bool> supportsArm64() async => false;

  @override
  Future<File> download(Uri url,
      {required ProgressCallback onProgress, required CancelToken cancel}) {
    onProgress(50, 100);
    return downloaded.future;
  }

  @override
  Future<bool> install(File file) async {
    installs++;
    return true;
  }
}
