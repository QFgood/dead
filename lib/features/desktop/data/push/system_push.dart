import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../../../core/network/network_exceptions.dart';
import '../../../../core/storage/secure_store.dart';
import 'ntfy_realtime_service.dart';
import 'push_settings.dart';

bool get supportsSystemPush =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);
bool get supportsBackgroundPush =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

const _notificationDrawable = 'ic_stat_dockdesk';
const _foregroundNotificationIcon = NotificationIcon(
  metaDataName: 'com.qfgood.dockdesk.foreground_notification_icon',
);

class SystemPush {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;
  void Function(String? node)? _onTap;
  static const channel = AndroidNotificationChannel(
    'dockdesk_heads_up_v2',
    'DockDesk 即时通知',
    description: 'Docker 和巡影的即时消息',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
  );

  Future<void> initialize({void Function(String? node)? onTap}) {
    if (onTap != null) _onTap = onTap;
    return _ready ??=
        _initialize().catchError((Object error, StackTrace stack) {
      _ready = null;
      Error.throwWithStackTrace(error, stack);
    });
  }

  Future<void> _initialize() async {
    if (!supportsSystemPush) return;
    await _plugin.initialize(
        const InitializationSettings(
            android: AndroidInitializationSettings(_notificationDrawable),
            iOS: DarwinInitializationSettings(
                requestAlertPermission: false,
                requestSoundPermission: false,
                requestBadgePermission: false)),
        onDidReceiveNotificationResponse: (response) =>
            _onTap?.call(response.payload));
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
  }

  Future<String?> launchedByNotification() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    return details?.didNotificationLaunchApp == true
        ? details?.notificationResponse?.payload
        : null;
  }

  Future<bool> requestPermission() async {
    await initialize();
    if (supportsBackgroundPush) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (await android?.areNotificationsEnabled() == true) return true;
      return await android?.requestNotificationsPermission() ?? false;
    }
    if (supportsSystemPush) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                  IOSFlutterLocalNotificationsPlugin>()
              ?.requestPermissions(alert: true, sound: true, badge: true) ??
          false;
    }
    return false;
  }

  Future<void> verifyBannerSettings() async {
    if (!supportsBackgroundPush) return;
    await initialize();
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (await android?.areNotificationsEnabled() == false) {
      throw const NetworkException(
          'POST_NOTIFICATIONS 未授权，请在系统或卓易通设置中允许 DockDesk 通知。');
    }
    final channels = await android?.getNotificationChannels();
    final configured =
        channels?.where((item) => item.id == channel.id).firstOrNull;
    if (configured != null &&
        configured.importance.value < Importance.high.value) {
      throw const NetworkException('系统已降低「DockDesk 即时通知」的重要性，请在系统或卓易通设置中开启横幅。');
    }
  }

  Future<void> show(String node, NtfyMessage event) async {
    if (!supportsSystemPush) return;
    await initialize();
    if (supportsBackgroundPush &&
        await _plugin
                .resolvePlatformSpecificImplementation<
                    AndroidFlutterLocalNotificationsPlugin>()
                ?.areNotificationsEnabled() ==
            false) {
      throw const NetworkException(
          'POST_NOTIFICATIONS 未授权，请在系统或卓易通设置中允许 DockDesk 通知。');
    }
    var id = 0;
    for (final code in '$node:${event.key}'.codeUnits) {
      id = (id * 31 + code) & 0x3fffffff;
    }
    await _plugin.show(
        id,
        event.title,
        event.body,
        const NotificationDetails(
            android: AndroidNotificationDetails(
                'dockdesk_heads_up_v2', 'DockDesk 即时通知',
                importance: Importance.max,
                priority: Priority.high,
                playSound: true,
                enableVibration: true,
                category: AndroidNotificationCategory.message,
                icon: _notificationDrawable),
            iOS: DarwinNotificationDetails(
                presentAlert: true,
                presentBanner: true,
                presentList: true,
                presentSound: true)),
        payload: node);
  }
}

final systemPush = SystemPush();
const _activePushKey = 'dockdesk_ntfy_active';

Future<void> startNtfyBackground(PushConnection config,
    {required bool restart}) async {
  FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
          channelId: 'dockdesk_ntfy_connection',
          channelName: 'DockDesk 后台接收',
          channelImportance: NotificationChannelImportance.LOW,
          priority: NotificationPriority.LOW,
          playSound: false,
          enableVibration: false,
          onlyAlertOnce: true),
      iosNotificationOptions:
          const IOSNotificationOptions(showNotification: false),
      foregroundTaskOptions: ForegroundTaskOptions(
          eventAction: ForegroundTaskEventAction.nothing(),
          allowWifiLock: true));
  final secure = const SecureStore();
  await secure.write(activePushTokenKey(config.nodeId), config.token);
  await FlutterForegroundTask.saveData(
      key: _activePushKey,
      value: jsonEncode({
        'url': config.url.toString(),
        'websocket': config.websocket?.toString(),
        'nodeId': config.nodeId,
        'topics': config.topics,
      }));
  if (restart) {
    // Restart reuses persisted notification options, including on upgrades.
    final updated = await FlutterForegroundTask.updateService(
        notificationIcon: _foregroundNotificationIcon);
    if (updated is ServiceRequestFailure) throw updated.error;
  }
  final result = restart
      ? await FlutterForegroundTask.restartService()
      : await FlutterForegroundTask.startService(
          serviceId: 7451,
          serviceTypes: [ForegroundServiceTypes.dataSync],
          notificationTitle: 'DockDesk 正在接收通知',
          notificationText: '保持 ntfy 订阅连接',
          notificationIcon: _foregroundNotificationIcon,
          callback: startNtfyTask);
  if (result is ServiceRequestFailure) throw result.error;
}

@pragma('vm:entry-point')
void startNtfyTask() {
  DartPluginRegistrant.ensureInitialized();
  FlutterForegroundTask.setTaskHandler(_NtfyTask());
}

class _NtfyTask extends TaskHandler {
  final _inbox = NtfyInbox();
  NtfyRealtimeService? _connection;
  String? _nodeId;
  String? _transport;

  void _reportConnection() {
    FlutterForegroundTask.sendDataToMain({
      'nodeId': _nodeId,
      'transport': _transport,
      'kind': 'connection',
    });
  }

  @override
  void onReceiveData(Object data) {
    if (jsonMap(data)['request'] == 'push-status') _reportConnection();
  }

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    final stored =
        await FlutterForegroundTask.getData<String>(key: _activePushKey);
    if (stored == null) return;
    final config = jsonMap(jsonDecode(stored));
    final base = webUri(jsonString(config['url']));
    final topics = parseNtfyTopics(jsonString(config['topics']));
    final node = jsonString(config['nodeId']);
    if (base == null || topics == null || node.isEmpty) return;
    _nodeId = node;
    final secure = const SecureStore();
    final token = await secure.read(activePushTokenKey(node)) ??
        await secure.read(pushTokenKey(node));
    _connection = NtfyRealtimeService(
        base: base,
        websocket: parsePushWebsocket(jsonString(config['websocket'])),
        topics: topics,
        token: token,
        onTransportChanged: (transport) {
          _transport = transport;
          _reportConnection();
        },
        onDiagnostic: (message) => FlutterForegroundTask.sendDataToMain({
              'kind': 'diagnostic',
              'nodeId': node,
              'message': message,
            }),
        onMessage: (message) async {
          if (!await _inbox.add(node, message)) return;
          FlutterForegroundTask.sendDataToMain({'nodeId': node});
          await systemPush.show(node, message);
        });
    _connection!.start();
  }

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _connection?.stop();
  }
}
