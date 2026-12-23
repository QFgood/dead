import 'package:flutter/foundation.dart';

import '../../../../core/network/network_exceptions.dart';

@immutable
class ScoutActivity {
  ScoutActivity(
      {required this.id,
      required this.title,
      required this.status,
      this.kind = '',
      this.storageId,
      this.position,
      this.missing = 0,
      this.percent,
      this.obtained,
      this.needed,
      this.step = '',
      this.seasonLabel = '',
      Iterable<int> seasons = const []})
      : seasons = List.unmodifiable(seasons);

  final String id, title, status, kind, step, seasonLabel;
  final String? storageId;
  final int? position, percent, obtained, needed;
  final int missing;
  final List<int> seasons;

  bool get queued => status == 'queued';
  bool get failed => const ['failed', 'error', 'failure'].contains(status);

  factory ScoutActivity.fromJson(Json json) {
    final progress = jsonMap(json['progress']);
    final seasons =
        jsonList(json['seasonNumbers']).map(jsonInt).whereType<int>().toList();
    final season = jsonInt(json['seasonNumber']);
    return ScoutActivity(
      id: jsonString(json['trackedSeasonId'], jsonString(json['runId'],
          jsonString(json['workflowRunId'], jsonString(json['id'])))),
      title: jsonString(json['title'], '未命名任务'),
      status: jsonString(json['status']),
      kind: jsonString(json['kind']),
      storageId: json['connectedStorageId'] is String
          ? json['connectedStorageId']
          : null,
      position: jsonInt(json['queuePosition']),
      missing: jsonInt(json['missingCount']) ?? 0,
      percent: jsonInt(progress['percent']),
      obtained: jsonInt(progress['obtained']),
      needed: jsonInt(progress['needed']),
      step: jsonString(json['message'], jsonString(progress['activity'])),
      seasonLabel: jsonString(json['seasonLabel']),
      seasons: seasons.isNotEmpty ? seasons : [if (season != null) season],
    );
  }

  Json toJson() => {
        'runId': id,
        'title': title,
        'status': status,
        'kind': kind,
        'connectedStorageId': storageId,
        'queuePosition': position,
        'missingCount': missing,
        'seasonLabel': seasonLabel,
        'seasonNumbers': seasons,
        'progress': {
          'percent': percent,
          'obtained': obtained,
          'needed': needed,
          'activity': step
        }
      };

  ScoutActivity copyWith(
          {String? status, int? percent, String? step, int? position}) =>
      ScoutActivity(
          id: id,
          title: title,
          status: status ?? this.status,
          kind: kind,
          step: step ?? this.step,
          seasonLabel: seasonLabel,
          storageId: storageId,
          position: position ?? this.position,
          percent: percent ?? this.percent,
          missing: missing,
          obtained: obtained,
          needed: needed,
          seasons: seasons);
}

@immutable
class ScoutNotification {
  const ScoutNotification(
      {required this.id,
      required this.title,
      required this.body,
      this.kind = '',
      this.createdAt});
  final String id, title, body, kind;
  final DateTime? createdAt;

  factory ScoutNotification.fromJson(Json json) => ScoutNotification(
        id: jsonString(json['id']),
        title: jsonString(json['title'], '巡影动态'),
        body: jsonString(json['body']),
        kind: jsonString(json['kind']),
        createdAt: DateTime.tryParse(jsonString(json['createdAt'])),
      );

  Json toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'kind': kind,
        'createdAt': createdAt?.toIso8601String()
      };
  ScoutNotification copyWith(
          {String? id,
          String? title,
          String? body,
          String? kind,
          DateTime? createdAt}) =>
      ScoutNotification(
          id: id ?? this.id,
          title: title ?? this.title,
          body: body ?? this.body,
          kind: kind ?? this.kind,
          createdAt: createdAt ?? this.createdAt);
}

@immutable
class ScoutActivityFeed {
  ScoutActivityFeed(
      {Iterable<ScoutActivity> active = const [],
      Iterable<ScoutActivity> paused = const [],
      Iterable<ScoutActivity> recent = const [],
      Iterable<ScoutNotification> notifications = const [],
      this.canManage = true})
      : active = List.unmodifiable(active),
        paused = List.unmodifiable(paused),
        recent = List.unmodifiable(recent),
        notifications = List.unmodifiable(notifications);
  final List<ScoutActivity> active, recent, paused;
  final List<ScoutNotification> notifications;
  final bool canManage;

  factory ScoutActivityFeed.fromJson(Json json, {bool canManage = true}) =>
      ScoutActivityFeed(
          canManage: canManage,
          paused: jsonList(json['paused'])
              .whereType<Map>()
              .map((item) => ScoutActivity.fromJson(jsonMap(item))),
          active: jsonList(json['active'])
              .whereType<Map>()
              .map((item) => ScoutActivity.fromJson(jsonMap(item))),
          recent: jsonList(json['recentCompleted'])
              .whereType<Map>()
              .map((item) => ScoutActivity.fromJson(jsonMap(item))),
          notifications: jsonList(json['recent'])
              .whereType<Map>()
              .map((item) => ScoutNotification.fromJson(jsonMap(item))));

  Json toJson() => {
        'paused': paused.map((item) => item.toJson()).toList(),
        'active': active.map((item) => item.toJson()).toList(),
        'recentCompleted': recent.map((item) => item.toJson()).toList(),
        'recent': notifications.map((item) => item.toJson()).toList()
      };

  ScoutActivityFeed copyWith(
          {Iterable<ScoutActivity>? active,
          Iterable<ScoutActivity>? paused,
          Iterable<ScoutActivity>? recent,
          Iterable<ScoutNotification>? notifications,
          bool? canManage}) =>
      ScoutActivityFeed(
          active: active ?? this.active,
          paused: paused ?? this.paused,
          recent: recent ?? this.recent,
          notifications: notifications ?? this.notifications,
          canManage: canManage ?? this.canManage);
}
