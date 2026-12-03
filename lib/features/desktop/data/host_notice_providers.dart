import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/module/app_module_registry.dart';
import '../../../core/network/network_exceptions.dart';
import '../../../core/storage/prefs_store.dart';
import '../../auth/presentation/auth_controller.dart';
import '../domain/host_notice.dart';
import 'node_overview_client.dart';

typedef HostNoticeFeed = ({List<HostNotice> notices, bool partial});

final hostNoticeFeedProvider =
    FutureProvider.autoDispose<HostNoticeFeed>((ref) async {
  final client = ref.watch(nodeOverviewProvider);
  final stacks = ref.watch(stacksProvider);
  final registry = ref.watch(appModuleRegistryProvider);
  if (client == null) return (notices: const <HostNotice>[], partial: false);

  var current = true;
  ref.onDispose(() => current = false);
  final remote = await client.notifications();
  if (remote != null) return (notices: _sorted(remote), partial: false);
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
    notices:
        _sorted([...client.localNotices, ...batches.expand((batch) => batch)]),
    partial: partial
  );
});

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

final hasUnreadHostNoticesProvider = Provider.autoDispose<bool>((ref) {
  final node = ref.watch(authProvider);
  if (node == null) return false;
  final feed = ref.watch(hostNoticeFeedProvider).valueOrNull;
  final disposition = ref.watch(noticeDispositionProvider(node.id)).valueOrNull;
  if (feed == null || disposition == null) return false;
  return feed.notices.any((note) =>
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
