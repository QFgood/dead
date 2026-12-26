import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';

@immutable
class HostNotice {
  const HostNotice({
    required this.id,
    required this.source,
    required this.title,
    required this.summary,
    required this.createdAt,
    this.stackName,
    this.sourceId,
    this.sourceName,
    this.level,
    this.read = false,
    this.remoteId,
  });

  final String id, source, title, summary;
  final String? sourceId, sourceName, level;
  final DateTime createdAt;
  final String? stackName, remoteId;
  final bool read;

  static String normalizeSource(String source) => switch (source.toLowerCase()) {
        '' || 'linux' || 'system' => 'system',
        'scout' || 'mediary-scout' || 'mediary_scout' => 'mediary_scout',
        'uptime-kuma' || 'uptime_kuma' || 'kuma' => 'uptime_kuma',
        _ => source,
      };

  static HostNotice? fromServer(Json json) {
    final rawId = json['id'];
    final id = rawId is String || rawId is int ? rawId.toString() : '';
    final timestamp = DateTime.tryParse(jsonString(json['createdAt']));
    if (id.isEmpty || timestamp == null) return null;
    final rawSource = jsonString(json['moduleId'],
        jsonString(json['source'], jsonString(json['sourceId'], 'system')));
    final sourceName = jsonString(json['sourceName']).trim();
    final level = jsonString(json['level']).trim();
    final stack = jsonString(json['stackName']);
    return HostNotice(
      id: 'server:$id',
      remoteId: id,
      sourceId: jsonString(json['sourceId'], jsonString(json['source'])),
      source: normalizeSource(rawSource),
      sourceName: sourceName.isEmpty ? null : sourceName,
      level: level.isEmpty ? null : level,
      title: jsonString(json['title'], '通知'),
      summary: jsonString(json['summary'], jsonString(json['body'])),
      createdAt: timestamp,
      stackName: stack.isEmpty ? null : stack,
      read: json['read'] == true ||
          json['isRead'] == true ||
          DateTime.tryParse(jsonString(json['readAt'])) != null,
    );
  }
}

@immutable
class NoticeDisposition {
  NoticeDisposition(
      {Iterable<String> read = const [], Iterable<String> deleted = const []})
      : read = Set.unmodifiable(read),
        deleted = Set.unmodifiable(deleted);

  factory NoticeDisposition.fromJson(Json json) => NoticeDisposition(
        read: jsonList(json['read']).whereType<String>(),
        deleted: jsonList(json['deleted']).whereType<String>(),
      );

  final Set<String> read, deleted;

  bool isUnread(HostNotice notice) => !notice.read && !read.contains(notice.id);

  NoticeDisposition markRead(Iterable<String> ids) => NoticeDisposition(
        read: {...read, ...ids},
        deleted: deleted,
      );

  NoticeDisposition delete(String id) => NoticeDisposition(
        read: read.where((entry) => entry != id),
        deleted: {...deleted, id},
      );

  Json toJson() => {'read': read.toList(), 'deleted': deleted.toList()};
}
