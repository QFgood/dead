import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/network/network_exceptions.dart';
import '../../../auth/presentation/auth_controller.dart';
import '../../data/host_notice_providers.dart';
import '../../data/push/ntfy_realtime_service.dart';
import '../../data/push/push_settings.dart';
import '../../data/push/system_push.dart';

final desktopTabProvider = StateProvider<int>((ref) => 0);
final ntfyBackgroundActiveProvider = StateProvider<bool>((ref) => false);
final ntfyTransportProvider = StateProvider<String?>((ref) => null);
final ntfyDiagnosticsProvider = StateProvider<List<String>>((ref) => const []);

void recordPushDiagnostic(WidgetRef ref, String message) {
  final logs = ref.read(ntfyDiagnosticsProvider.notifier);
  final timestamp =
      DateTime.now().toLocal().toIso8601String().substring(11, 19);
  logs.state = ['[$timestamp] $message', ...logs.state.take(19)];
}

class NtfyAppBridge extends ConsumerStatefulWidget {
  const NtfyAppBridge({super.key, required this.router, required this.child});
  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<NtfyAppBridge> createState() => _NtfyAppBridgeState();
}

class _NtfyAppBridgeState extends ConsumerState<NtfyAppBridge>
    with WidgetsBindingObserver {
  final _inbox = NtfyInbox();
  NtfyRealtimeService? _socket;
  PushConnection? _configured;
  Future<void> _pending = Future.value();
  Timer? _refresh;
  bool _visible = true;
  bool _askedPermission = false;

  @override
  void initState() {
    super.initState();
    if (!supportsSystemPush) return;
    WidgetsBinding.instance.addObserver(this);
    if (supportsBackgroundPush) {
      FlutterForegroundTask.initCommunicationPort();
      FlutterForegroundTask.addTaskDataCallback(_onBackgroundMessage);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialize());
  }

  Future<void> _initialize() async {
    if (!mounted) return;
    try {
      await systemPush.initialize(onTap: _openNotices);
      final launched = await systemPush.launchedByNotification();
      if (launched != null) await _openNotices(launched);
    } on MissingPluginException {
      // Host-side Flutter tests have no mobile plugins registered.
    } on PlatformException catch (error) {
      if (mounted) {
        recordPushDiagnostic(ref, '初始化系统通知 · ${pushErrorDetails(error)}');
      }
    }
  }

  Future<void> _openNotices(String? nodeId) async {
    if (!mounted || nodeId == null || nodeId.isEmpty) return;
    if (ref.read(authProvider) == null) {
      await ref.read(restoreSessionProvider.future);
      if (!mounted) return;
    }
    if (ref.read(authProvider)?.id != nodeId) return;
    ref.read(desktopTabProvider.notifier).state = 1;
    widget.router.go('/desktop');
  }

  void _onBackgroundMessage(Object data) {
    if (!mounted) return;
    final payload = jsonMap(data);
    final nodeId = jsonString(payload['nodeId']);
    if (nodeId != ref.read(authProvider)?.id) return;
    switch (payload['kind']) {
      case 'connection':
        _connectionChanged(nodeId, payload['transport'] as String?);
      case 'diagnostic':
        recordPushDiagnostic(ref, jsonString(payload['message']));
      default:
        _noticeChanged(nodeId);
    }
  }

  void _connectionChanged(String nodeId, String? transport) {
    if (mounted && ref.read(authProvider)?.id == nodeId) {
      ref.read(ntfyTransportProvider.notifier).state = transport;
    }
  }

  void _noticeChanged(String nodeId) {
    if (!mounted || ref.read(authProvider)?.id != nodeId) return;
    ref.invalidate(ntfyNoticeInboxProvider(nodeId));
    ref.invalidate(hostNoticeFeedProvider);
    _refresh?.cancel();
    // The Dockge HTTP relay and the ntfy WebSocket deliver independently.
    _refresh = Timer(const Duration(seconds: 2), () {
      if (mounted && ref.read(authProvider)?.id == nodeId) {
        ref.invalidate(hostNoticeFeedProvider);
      }
    });
  }

  void _queue(PushConnection? connection, {bool stopBackground = false}) {
    _pending = _pending.then((_) async {
      if (mounted) await _reconcile(connection, stopBackground);
    }).catchError((Object error) {
      if (mounted) {
        ref.read(ntfyBackgroundActiveProvider.notifier).state = false;
        ref.read(ntfyTransportProvider.notifier).state = null;
        recordPushDiagnostic(ref, pushErrorDetails(error));
      }
    });
  }

  Future<void> _reconcile(PushConnection? config, bool stopBackground) async {
    final old = _configured;
    if (config == old && _socket != null && _visible) return;
    await _socket?.stop();
    _socket = null;
    if (!mounted) return;
    if (old != config) ref.read(ntfyTransportProvider.notifier).state = null;
    if (supportsBackgroundPush) {
      var background = false;
      try {
        var running = await FlutterForegroundTask.isRunningService;
        if (!mounted) return;
        if (running &&
            (stopBackground || config != null && !config.background)) {
          await FlutterForegroundTask.stopService();
          running = false;
        }
        background = running && config?.background == true;
        if (config != null &&
            config.background &&
            _visible &&
            (config != old || !running)) {
          background = false;
          if (!await systemPush.requestPermission()) {
            throw const NetworkException(
                'POST_NOTIFICATIONS 未授权，请在系统或卓易通设置中允许 DockDesk 通知。');
          }
          if (!mounted) return;
          await startNtfyBackground(config, restart: running);
          background = true;
        }
      } catch (error) {
        if (!mounted) return;
        final message = '后台服务启动或切换失败，继续使用前台订阅 · ${pushErrorDetails(error)}';
        recordPushDiagnostic(ref, message);
        if (_visible) {
          ScaffoldMessenger.maybeOf(context)
              ?.showSnackBar(SnackBar(content: Text(message)));
        }
      }
      if (!mounted) return;
      ref.read(ntfyBackgroundActiveProvider.notifier).state = background;
      if (background) {
        FlutterForegroundTask.sendDataToTask({'request': 'push-status'});
        _configured = config;
        return;
      }
    }
    _configured = config;
    if (config == null || !_visible || !mounted) return;
    _socket = NtfyRealtimeService(
        base: config.url,
        websocket: config.websocket,
        topics: config.topics.split(','),
        token: config.token,
        onTransportChanged: (transport) =>
            _connectionChanged(config.nodeId, transport),
        onDiagnostic: (message) {
          if (mounted && ref.read(authProvider)?.id == config.nodeId) {
            recordPushDiagnostic(ref, message);
          }
        },
        onMessage: (message) async {
          if (!await _inbox.add(config.nodeId, message)) return;
          _noticeChanged(config.nodeId);
          await systemPush.show(config.nodeId, message);
        })
      ..start();
    if (!_askedPermission && !config.background) {
      _askedPermission = true;
      unawaited(_requestPermission());
    }
  }

  Future<void> _requestPermission() async {
    try {
      if (!await systemPush.requestPermission() && mounted) {
        recordPushDiagnostic(ref, '系统未允许通知，请在系统或卓易通设置中开启。');
      }
    } catch (error) {
      if (mounted) recordPushDiagnostic(ref, pushErrorDetails(error));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _visible = state == AppLifecycleState.resumed;
    final node = ref.read(authProvider);
    if (_visible && node != null && !node.isMock) _noticeChanged(node.id);
    _queue(ref.read(pushConnectionProvider));
  }

  @override
  Widget build(BuildContext context) {
    if (supportsSystemPush) {
      ref.listen(
          pushConnectionProvider,
          (before, after) =>
              _queue(after, stopBackground: before != null && after == null));
      ref.listen(authProvider, (before, after) {
        if (before?.id != after?.id) {
          ref.read(ntfyTransportProvider.notifier).state = null;
          ref.read(ntfyDiagnosticsProvider.notifier).state = const [];
          if (after == null) _queue(null, stopBackground: true);
        }
      });
    }
    return widget.child;
  }

  @override
  void dispose() {
    _refresh?.cancel();
    unawaited(_socket?.stop());
    WidgetsBinding.instance.removeObserver(this);
    if (supportsBackgroundPush) {
      FlutterForegroundTask.removeTaskDataCallback(_onBackgroundMessage);
    }
    super.dispose();
  }
}
