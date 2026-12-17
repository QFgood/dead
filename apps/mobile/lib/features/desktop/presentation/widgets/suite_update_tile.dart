import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/network/network_exceptions.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../../../core/widgets/tactile_card.dart';
import '../../data/node_overview_client.dart';

class SuiteUpdateTile extends StatelessWidget {
  const SuiteUpdateTile({super.key});

  @override
  Widget build(BuildContext context) => TactileCard(
        onTap: () => showDialog<void>(
          context: context,
          builder: (_) => Consumer(builder: (context, ref, _) {
            final client = ref.watch(nodeOverviewProvider);
            if (client is! RestNodeOverviewClient) {
              return AlertDialog(
                title: const Text('服务端更新'),
                content: const Text('请先连接真实 Dockge 节点。'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('关闭')),
                ],
              );
            }
            return SuiteUpdateDialog(
                key: ObjectKey(client), request: client.suiteUpdate);
          }),
        ),
        child: const ListTile(
          leading: Icon(Icons.system_update_alt_rounded),
          title: Text('服务端更新'),
          subtitle: Text('巡影、Dockge 与官方 PanSou'),
          trailing: ListEndBadge.chevron(),
        ),
      );
}

class SuiteUpdateDialog extends StatefulWidget {
  const SuiteUpdateDialog({super.key, required this.request});
  final Future<Json> Function({String? target, required bool local}) request;

  @override
  State<SuiteUpdateDialog> createState() => _SuiteUpdateDialogState();
}

class _SuiteUpdateDialogState extends State<SuiteUpdateDialog> {
  static const labels = {
    'scout': '巡影（Scout）',
    'dockge': ' Dockge',
    'pansou': '官方 PanSou',
  };
  Json? _status;
  String? _target, _error;
  bool _loading = true, _restarting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load([String? target]) async {
    setState(() {
      _loading = true;
      _target = target;
      _error = null;
    });
    try {
      var data = await widget.request(target: target, local: false);
      if (!mounted) return;
      final restart = data['restarting'] == true;
      if (restart || data['busy'] == true) {
        setState(() {
          _restarting = restart;
          _target ??= data['runningTarget'] as String?;
          if (!restart) _status = data;
        });
        final until = DateTime.now().add(Duration(minutes: restart ? 5 : 40));
        while (mounted) {
          await Future<void>.delayed(const Duration(seconds: 3));
          if (!mounted) return;
          if (DateTime.now().isAfter(until)) {
            throw const NetworkException('等待更新超时，请重新检查节点状态。');
          }
          try {
            data = await widget.request(local: true);
          } catch (_) {
            if (_target != 'dockge') rethrow;
            continue;
          }
          if (data['busy'] != true) break;
        }
        if (!mounted) return;
        data = await widget.request(local: false);
      }
      if (mounted) setState(() => _status = data);
    } catch (error) {
      if (mounted) setState(() => _error = NetworkException.describeRequest(error));
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _target = null;
          _restarting = false;
        });
      }
    }
  }

  Future<void> _confirm(String target) async {
    final label = labels[target]!;
    if (await confirmAction(context, '更新$label？',
            '将重建或替换所选服务，期间连接可能短暂中断。其他服务保持运行。',
            action: '确认更新') &&
        mounted && !_loading) {
      await _load(target);
    }
  }

  String _sha(Object? value) =>
      value is String && value.length >= 8 ? value.substring(0, 8) : '未知';

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final data = _status;
    final last = jsonMap(data?['lastResult']);
    return AlertDialog(
      title: const Text('服务端更新'),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_loading) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 12),
            Text(_restarting
                ? '正在平滑重启并重连...'
                : _target == null ? '正在检查更新...' : '正在更新${labels[_target]}...'),
          ],
          if (_error != null) Text(_error!, style: TextStyle(color: colors.error)),
          if (data?['configured'] == false)
            const Text('节点未配置合仓目录，请检查 DOCKDESK_SUITE_DIR。'),
          if (data?['configured'] == true) ...[
            Text('本地 HEAD  ${_sha(data?['currentSha'])}'),
            Text('GitHub main  ${_sha(data?['latestSha'])}'),
            if (data?['latestSha'] == null)
              const Text('暂时无法读取 GitHub 最新提交')
            else if (data?['hasUpdate'] == true)
              Text('有新提交 · ${data?['latestMessage']}',
                  style: TextStyle(color: colors.primary))
            else
              const Text('本地代码已同步，服务可分别更新'),
            if (!_loading && last.isNotEmpty && _error == null)
              Text('${labels[last['target']]} · ${last['message']}',
                  style: TextStyle(color: last['ok'] == true ? colors.primary : colors.error)),
            const SizedBox(height: 12),
            for (final entry in labels.entries)
              FilledButton.tonal(
                onPressed: _loading ? null : () => _confirm(entry.key),
                child: Text('更新${entry.value}'),
              ),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: _loading ? null : () => _load(), child: const Text('重新检查')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('关闭')),
      ],
    );
  }
}
