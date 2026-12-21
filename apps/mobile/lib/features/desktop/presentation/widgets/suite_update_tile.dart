import 'package:dockdesk/core/widgets/dock_button.dart';
import 'dart:async';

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
                  DockTextButton(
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

  String? _phase;
  Timer? _poll;
  bool _polling = false;

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  void _progress(Json data) {
    final next = data['phase'] as String?;
    if (mounted && next != _phase) {
      setState(() => _phase = next);
    }
  }

  Future<void> _checkProgress(Timer timer) async {
    if (_polling) return;
    _polling = true;
    try {
      final snapshot = await widget.request(local: true);
      if (timer.isActive) _progress(snapshot);
    } catch (_) {
      // Progress is optional. The POST reports command failures.
    } finally {
      _polling = false;
    }
  }

  String get _progressLabel {
    if (_restarting || _phase == 'restarting') {
      return '正在平滑重启 Dockge 并重连...';
    }
    if (_target == 'auto') {
      return switch (_phase) {
        'scout' => '正在自动更新巡影...',
        'pansou' => '正在自动更新官方 PanSou...',
        'dockge' => '正在构建 Dockge...',
        _ => '正在检查代码与 PanSou 镜像...',
      };
    }
    return _target == null ? '正在检查更新...' : '正在更新${labels[_target]}...';
  }

  Future<void> _load([String? target]) async {
    setState(() {
      _loading = true;
      _target = target;
      _phase = null;
      _error = null;
    });
    try {
      if (target == 'auto') {
        _poll = Timer.periodic(const Duration(seconds: 2), _checkProgress);
      }
      var data = await widget.request(target: target, local: false);
      _poll?.cancel();
      if (!mounted) return;
      final restart = data['restarting'] == true;
      if (restart || data['busy'] == true) {
        setState(() {
          _restarting = restart;
          _target ??= data['runningTarget'] as String?;
          _phase = data['phase'] as String?;
          if (!restart) _status = data;
        });
        final until = DateTime.now().add(restart
            ? const Duration(minutes: 5)
            : const Duration(hours: 3));
        while (mounted) {
          await Future<void>.delayed(const Duration(seconds: 3));
          if (!mounted) return;
          if (DateTime.now().isAfter(until)) {
            throw const NetworkException('等待更新超时，请重新检查节点状态。');
          }
          try {
            data = await widget.request(local: true);
          } catch (_) {
            if (!restart && _target != 'dockge' && _target != 'auto') rethrow;
            continue;
          }
          if (data['busy'] != true) break;
          _progress(data);
        }
        if (!mounted) return;
        data = await widget.request(local: false);
      }
      if (mounted) setState(() => _status = data);
    } catch (error) {
      if (mounted) {
        setState(() => _error = NetworkException.describeRequest(error));
      }
    } finally {
      _poll?.cancel();
      if (mounted) {
        setState(() {
          _loading = false;
          _target = null;
          _restarting = false;
        });
      }
    }
  }

  String _summary(Json result) {
    final names = jsonList(result['targets'])
        .map((key) => labels[key]?.trim())
        .whereType<String>()
        .join('、');
    final message = result['message'] == 'restarting'
        ? '重启未确认，请检查 Dockge'
        : jsonString(result['message']);
    if (names.isNotEmpty) {
      return result['ok'] == false ? '$message，已更新 $names' : '已更新 $names';
    }
    return result['target'] == 'auto' || result['target'] == null
        ? message
        : '${labels[result['target']]} · $message';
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
    final last = jsonMap(data?['lastResult'] ?? data);
    final summary = jsonString(data?['latestMessage']);
    return AlertDialog(
      title: const Text('服务端更新'),
      scrollable: true,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (data?['configured'] == true) ...[
            DockPrimaryButton(
              onPressed: _loading ? null : () => _load('auto'),
              icon: const Icon(Icons.system_update_alt_rounded),
              child: const Text('一键检查并自动更新'),
            ),
            const SizedBox(height: 12),
          ],
          if (_loading) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 12),
            Text(_progressLabel),
          ],
          if (_error != null)
            Text(_error!, style: TextStyle(color: colors.error)),
          if (data?['configured'] == false)
            const Text('节点未配置合仓目录，请检查 DOCKDESK_SUITE_DIR。'),
          if (data?['configured'] == true) ...[
            if (!_loading && _error == null && _summary(last).isNotEmpty)
              Text(_summary(last),
                  style: TextStyle(
                      color: last['ok'] == false ? colors.error : colors.primary)),
            const SizedBox(height: 12),
            Text('本地 HEAD  ${_sha(data?['currentSha'])}'),
            Text('GitHub main  ${_sha(data?['latestSha'])}'),
            if (data?['latestSha'] == null)
              const Text('暂时无法读取 GitHub 最新提交')
            else if (data?['hasUpdate'] == true)
              Text(summary.isEmpty ? '有新提交' : '有新提交 · $summary',
                  style: TextStyle(color: colors.primary))
            else
              const Text('本地代码已同步'),
            if (data?['supportsAuto'] != true)
              const Text('旧版节点请先在下方手动更新 Dockge。'),
            ExpansionTile(
              title: const Text('手动单独更新'),
              tilePadding: EdgeInsets.zero,
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final entry in labels.entries)
                  DockSecondaryButton(
                    onPressed: _loading ? null : () => _confirm(entry.key),
                    child: Text('更新${entry.value}'),
                  ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        DockTextButton(onPressed: _loading ? null : () => _load(), child: const Text('重新检查')),
        DockTextButton(onPressed: () => Navigator.pop(context), child: const Text('关闭')),
      ],
    );
  }
}
