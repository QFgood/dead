import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/module/app_module_registry.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../core/storage/prefs_store.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/host_notice.dart';
import 'node_overview_client.dart';
import 'push/ntfy_realtime_service.dart';

typedef HostNoticeFeed = ({List<HostNotice> notices, bool partial});

final ntfyNoticeInboxProvider = FutureProvider.autoDispose
    .family<List<HostNotice>, String>((ref, node) async {
  final items = await NtfyInbox().load(node);
  return items.map((item) => item.toNotice()).toList();
});

final hostNoticeFeedProvider =
    FutureProvider.autoDispose<HostNoticeFeed>((ref) async {
  final client = ref.watch(nodeOverviewProvider);
  final stacks = ref.watch(stacksProvider);
  final registry = ref.watch(appModuleRegistryProvider);
  if (client == null) return (notices: const <HostNotice>[], partial: false);

  var current = true;
  ref.onDispose(() => current = false);
  final node = ref.watch(authProvider);
  final inbox = node == null || node.isMock
      ? const <HostNotice>[]
      : await ref.watch(ntfyNoticeInboxProvider(node.id).future);
  if (!current) return (notices: const <HostNotice>[], partial: false);
  final List<HostNotice>? remote;
  try {
    remote = await client.notifications();
  } catch (_) {
    if (inbox.isEmpty) rethrow;
    return (notices: _sorted(inbox), partial: true);
  }
  if (remote != null) {
    return (notices: mergeNtfyNotices(remote, inbox), partial: false);
  }
  if (!current) return (notices: const <HostNotice>[], partial: false);

  var partial = false;
  final batches = await Future.wait(stacks.map((app) async {
    final module = registry.byId(app.matchedModuleId);
    if (module == null) return const <HostNotice>[];
    try {
      final notes = await module.loadNotifications(ref, app);
      return [
        for (final note in notes)
          HostNotice(
            id: jsonEncode([
              module.id,
              app.stackName,
              if (note.id.isNotEmpty)
                note.id
              else ...[
                note.title,
                note.summary,
                note.createdAt.toUtc().toIso8601String(),
              ],
            ]),
            source: module.id,
            stackName: app.stackName,
            title: note.title,
            summary: note.summary,
            createdAt: note.createdAt,
            read: note.read,
          ),
      ];
    } catch (_) {
      partial = true;
      return const <HostNotice>[];
    }
  }));
  return (
    notices: mergeNtfyNotices(
        [...client.localNotices, ...batches.expand((batch) => batch)], inbox),
    partial: partial
  );
});

List<HostNotice> mergeNtfyNotices(
    List<HostNotice> remote, List<HostNotice> inbox) {
  final pending = [...inbox];
  final published = <HostNotice>[];
  for (final item in remote) {
    final match = pending.indexWhere((entry) =>
        item.sourceId != null &&
        entry.sourceId == item.sourceId &&
        entry.title == item.title &&
        entry.summary == item.summary &&
        entry.createdAt.difference(item.createdAt).inSeconds.abs() < 60);
    if (match == -1) {
      published.add(item);
      continue;
    }
    final local = pending.removeAt(match);
    published.add(HostNotice(
        id: local.id,
        source: item.source,
        sourceId: item.sourceId,
        sourceName: item.sourceName ?? local.sourceName,
        level: item.level ?? local.level,
        title: item.title,
        summary: item.summary,
        createdAt: item.createdAt,
        stackName: item.stackName,
        read: item.read,
        remoteId: item.remoteId));
  }
  return _sorted([...published, ...pending]);
}

List<HostNotice> _sorted(Iterable<HostNotice> notices) {
  final unique = {for (final notice in notices) notice.id: notice};
  return List.unmodifiable(unique.values.toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt)));
}

final hostNoticeStoreProvider =
    Provider((ref) => HostNoticeStore(ref.watch(prefsStoreProvider)));

final noticeDispositionProvider =
    FutureProvider.autoDispose.family<NoticeDisposition, String>(
  (ref, nodeId) => ref.watch(hostNoticeStoreProvider).load(nodeId),
);

final visibleHostNoticesProvider =
    Provider.autoDispose<List<HostNotice>>((ref) {
  final node = ref.watch(authProvider);
  final feed = ref.watch(hostNoticeFeedProvider).valueOrNull;
  final remote = feed?.notices ?? const <HostNotice>[];
  if (node == null || node.isMock) return remote;
  final inbox = ref.watch(ntfyNoticeInboxProvider(node.id)).valueOrNull;
  return inbox == null ? remote : mergeNtfyNotices(remote, inbox);
});

final hasUnreadHostNoticesProvider = Provider.autoDispose<bool>((ref) {
  final node = ref.watch(authProvider);
  if (node == null) return false;
  final notices = ref.watch(visibleHostNoticesProvider);
  final disposition = ref.watch(noticeDispositionProvider(node.id)).valueOrNull;
  if (disposition == null) return false;
  return notices.any((note) =>
      !disposition.deleted.contains(note.id) && disposition.isUnread(note));
});

class HostNoticeStore {
  HostNoticeStore(this._prefs);
  final PrefsStore _prefs;
  Future<void> _pending = Future.value();

  String _key(String nodeId) => 'dockge:notices:$nodeId';

  Future<NoticeDisposition> load(String nodeId) async =>
      NoticeDisposition.fromJson(jsonMap(await _prefs.readJson(_key(nodeId))));

  Future<void> update(
      String nodeId, NoticeDisposition Function(NoticeDisposition) change) {
    final write = _pending.then((_) async {
      final next = change(await load(nodeId));
      await _prefs.writeJson(_key(nodeId), next.toJson());
    });
    _pending = write.then<void>((_) {}, onError: (Object _) {});
    return write;
  }
}
