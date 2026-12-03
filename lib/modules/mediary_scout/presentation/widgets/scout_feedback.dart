import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shimmer/shimmer.dart';

import '../../../../core/network/network_exceptions.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../scout_providers.dart';
import '../../data/scout_api_client.dart';

class ScoutFeedback extends ConsumerWidget {
  const ScoutFeedback(
      {super.key, this.error, this.instance, this.retry, this.settings});
  final Object? error;
  final ScoutInstance? instance;
  final VoidCallback? retry, settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final error = this.error;
    if (error == null) {
      return Shimmer.fromColors(
          baseColor: colors.bgSurfaceElevated,
          highlightColor: colors.bgSurface,
          child: const Column(children: [
            SizedBox(width: double.infinity, height: 74, child: Card()),
            SizedBox(height: 12),
            SizedBox(width: double.infinity, height: 74, child: Card()),
          ]));
    }
    final message = NetworkException.describeRequest(error);
    final instance = this.instance;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (instance != null)
                  Text('请求失败 (${instance.url})',
                      style: TextStyle(color: colors.statusError)),
                Text(message, style: TextStyle(color: colors.statusError)),
                Wrap(spacing: 8, children: [
                  if (retry != null)
                    TextButton(onPressed: retry, child: const Text('重试')),
                  if (settings != null)
                    TextButton(onPressed: settings, child: const Text('去修改端口')),
                  if (instance != null &&
                      error is NetworkException &&
                      (error.status == 401 ||
                          (error.status == 404 &&
                              error.message == ScoutApiClient.agentAccess)))
                    TextButton(
                        onPressed: () =>
                            configureScoutToken(context, ref, instance),
                        child: const Text('去填 Token')),
                ]),
              ],
            )));
  }
}

Future<void> configureScoutToken(
    BuildContext context, WidgetRef ref, ScoutInstance instance) async {
  // Use the active Navigator context because saving can refresh the error card.
  final navigator = Navigator.of(context);
  var value = '';
  final token = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Agent API Token'),
      content: TextField(
        obscureText: true,
        decoration: const InputDecoration(labelText: 'MEDIA_TRACK_AGENT_TOKEN'),
        onChanged: (text) => value = text.trim(),
        onSubmitted: (_) => Navigator.pop(context, value),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('取消')),
        FilledButton(
            onPressed: () => Navigator.pop(context, value),
            child: const Text('保存 Token')),
      ],
    ),
  );
  if (!context.mounted || token == null || token.isEmpty) return;
  try {
    final client = await ref.read(scoutClientProvider(instance).future);
    await client.saveToken(token);
    if (context.mounted) {
      ref.read(scoutPosterAuthRevisionProvider(instance).notifier).state++;
      ref.invalidate(scoutConfigProvider(instance));
      refreshScout(ref, instance);
    }
    if (navigator.mounted) showMessage(navigator.context, 'Agent Token 已保存');
  } catch (error) {
    if (navigator.mounted) showFailure(navigator.context, error);
  }
}

Future<void> showScoutLogin(BuildContext context, ScoutClient client,
        {required bool singleUser}) =>
    showDialog<void>(
        context: context,
        builder: (context) =>
            _ScoutLoginDialog(client: client, singleUser: singleUser));

class _ScoutLoginDialog extends StatefulWidget {
  const _ScoutLoginDialog({required this.client, required this.singleUser});
  final ScoutClient client;
  final bool singleUser;

  @override
  State<_ScoutLoginDialog> createState() => _ScoutLoginDialogState();
}

class _ScoutLoginDialogState extends State<_ScoutLoginDialog> {
  final _user = TextEditingController(), _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_password.text.isEmpty ||
        (!widget.singleUser && _user.text.trim().isEmpty)) {
      setState(() => _error = '请填写登录凭据。');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.client.login(_user.text.trim(), _password.text);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = NetworkException.describe(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('登录巡影'),
        content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (!widget.singleUser) ...[
            TextField(
                controller: _user,
                decoration: const InputDecoration(labelText: '巡影账号')),
            const SizedBox(height: 12),
          ],
          TextField(
              controller: _password,
              obscureText: true,
              decoration: InputDecoration(labelText: '巡影密码', errorText: _error),
              onSubmitted: (_) {
                if (!_busy) _login();
              }),
        ])),
        actions: [
          TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('取消')),
          FilledButton(
              onPressed: _busy ? null : _login,
              child: Text(_busy ? '登录中…' : '登录')),
        ],
      );
}

void refreshScout(WidgetRef ref, ScoutInstance instance) {
  ref.invalidate(scoutLibraryProvider(instance));
  ref.invalidate(scoutNotificationsProvider(instance));
  ref.invalidate(scoutBadgeProvider(instance));
}
