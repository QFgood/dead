import 'dart:async';

import 'package:flutter/material.dart';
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
final ntfyConnectedProvider = StateProvider<bool>((ref) => false);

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
  bool _asked = false;
  bool _loggingInFromPush = false;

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
      debugPrint('DockDesk notification setup: ${error.code}');
    }
  }

  Future<void> _openNotices(String? nodeId) async {
    if (!mounted || _loggingInFromPush) return;
    ref.read(desktopTabProvider.notifier).state = 1;
    if (ref.read(authProvider) != null) {
      widget.router.go('/desktop');
      return;
    }
    if (nodeId == null || nodeId.isEmpty || nodeId == 'mock') return;
    _loggingInFromPush = true;
    try {
      final nodes = await ref.read(recentNodesProvider.future);
      if (!mounted) return;
      final node = nodes.where((node) => node.id == nodeId).firstOrNull;
      if (node != null && ref.read(authProvider) == null) {
        await ref.read(authProvider.notifier).connect(node);
        if (mounted && ref.read(authProvider) != null) {
          widget.router.go('/desktop');
        }
      }
    } catch (_) {
      // The existing login screen handles expired sessions.
    } finally {
      _loggingInFromPush = false;
    }
  }

  void _onBackgroundMessage(Object data) {
    final payload = jsonMap(data);
    final nodeId = jsonString(payload['nodeId']);
    final connected = payload['connected'];
    if (connected is bool) {
      _connectionChanged(nodeId, connected);
    } else {
      _noticeChanged(nodeId);
    }
  }

  void _connectionChanged(String nodeId, bool connected) {
    if (mounted && ref.read(authProvider)?.id == nodeId) {
      ref.read(ntfyConnectedProvider.notifier).state = connected;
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
        ref.read(ntfyConnectedProvider.notifier).state = false;
        debugPrint('DockDesk ntfy connection: ${error.runtimeType}');
      }
    });
  }

  Future<void> _reconcile(PushConnection? config, bool stopBackground) async {
    final old = _configured;
    if (config == old && _socket != null && _visible) return;
    await _socket?.stop();
    _socket = null;
    if (!mounted) return;
    if (old != config) ref.read(ntfyConnectedProvider.notifier).state = false;
    if (supportsBackgroundPush) {
      final running = await FlutterForegroundTask.isRunningService;
      if (!mounted) return;
      if (running && (stopBackground || config != null && !config.background)) {
        await FlutterForegroundTask.stopService();
      }
      var background = running && config?.background == true;
      if (config != null &&
          config.background &&
          _visible &&
          (config != old || !running)) {
        if (!_asked) {
          _asked = true;
          await systemPush.requestPermission();
        }
        if (!mounted) return;
        background = await startNtfyBackground(config, restart: running);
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
    if (!_asked) {
      _asked = true;
      await systemPush.requestPermission();
    }
    if (!mounted) return;
    _socket = NtfyRealtimeService(
        base: config.url,
        websocket: config.websocket,
        topics: config.topics.split(','),
        token: config.token,
        onConnectionChanged: (connected) =>
            _connectionChanged(config.nodeId, connected),
        onMessage: (message) async {
          if (!await _inbox.add(config.nodeId, message)) return;
          _noticeChanged(config.nodeId);
          await systemPush.show(config.nodeId, message);
        })
      ..start();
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
        if (before != null && before.id != after?.id && after == null) {
          _queue(null, stopBackground: true);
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
