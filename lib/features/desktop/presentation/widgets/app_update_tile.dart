import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/network/network_exceptions.dart';
import '../../../../core/widgets/app_widgets.dart';
import '../../../../core/widgets/tactile_card.dart';
import '../../data/app_update.dart';

final _appVersionProvider = FutureProvider((ref) => PackageInfo.fromPlatform());

class AppUpdateTile extends ConsumerStatefulWidget {
  const AppUpdateTile({super.key});

  @override
  ConsumerState<AppUpdateTile> createState() => _AppUpdateTileState();
}

class _AppUpdateTileState extends ConsumerState<AppUpdateTile> {
  final _client = AppUpdateClient();
  bool _checking = false;

  @override
  void dispose() {
    _client.close();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() => _checking = true);
    try {
      final installed = releaseVersion(await ref
          .read(_appVersionProvider.future)
          .then((info) => info.version));
      if (installed == null) {
        throw const NetworkException('无法识别当前 App 版本。');
      }
      final release = await _client.latest();
      if (!mounted) return;
      if (!release.isNewerThan(installed)) {
        showMessage(context, '当前已是最新版本');
        return;
      }
      final android =
          !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
      final arm64 = android && await _client.supportsArm64();
      if (!mounted) return;
      await showDialog<void>(
          context: context,
          builder: (_) => _UpdateDialog(
              release: release,
              url: release.apk(supportsArm64: arm64),
              android: android,
              client: _client));
    } catch (error) {
      if (mounted) showFailure(context, error);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final version = ref.watch(_appVersionProvider).valueOrNull?.version;
    return TactileCard(
      glass: true,
      onTap: version == null || _checking ? null : _check,
      child: ListTile(
        leading: const Icon(Icons.system_update_outlined),
        title: const Text('检查更新'),
        subtitle: Text(version == null ? '当前版本不可用' : '当前版本 v$version'),
        trailing: _checking
            ? const SizedBox.square(
                dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({
    required this.release,
    required this.url,
    required this.android,
    required this.client,
  });

  final AppRelease release;
  final Uri? url;
  final bool android;
  final AppUpdateClient client;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  final _cancel = CancelToken();
  File? _apk;
  double? _progress;
  String? _message;
  bool _busy = false, _downloading = false;

  @override
  void dispose() {
    _cancel.cancel();
    super.dispose();
  }

  Future<void> _install() async {
    final url = widget.url;
    if (url == null) return;
    setState(() {
      _busy = true;
      _downloading = _apk == null;
      _progress = null;
      _message = null;
    });
    try {
      _apk ??= await widget.client.download(url, cancel: _cancel,
          onProgress: (received, total) {
        if (mounted && total > 0) {
          setState(() => _progress = (received / total).clamp(0.0, 1.0));
        }
      });
      if (!mounted) return;
      setState(() => _downloading = false);
      if (await widget.client.install(_apk!)) {
        if (mounted) Navigator.pop(context);
      } else if (mounted) {
        setState(() => _message = '请允许 DockDesk 安装未知应用，然后点「打开安装器」。');
      }
    } catch (error) {
      if (mounted) {
        setState(() => _message = error is PlatformException
            ? error.message ?? '无法打开系统安装器'
            : NetworkException.describeRequest(error));
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _downloading = false;
        });
      }
    }
  }

  Future<void> _browser() async {
    final url = widget.url;
    if (url == null) return;
    try {
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // A platform without an available browser can keep showing the dialog.
    }
    if (mounted) setState(() => _message = '无法打开浏览器。');
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('发现新版本 v${widget.release.version}'),
        content: SingleChildScrollView(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.release.notes.isEmpty
                    ? '此版本没有更新日志。'
                    : widget.release.notes),
                if (widget.url == null) const Text('此版本没有适合设备的 APK。'),
                if (_downloading) ...[
                  const SizedBox(height: 16),
                  LinearProgressIndicator(
                      value: _progress, semanticsLabel: 'APK 下载进度'),
                  Text(_progress == null
                      ? '正在下载…'
                      : '已下载 ${(_progress! * 100).floor()}%'),
                ],
                if (_message != null) ...[
                  const SizedBox(height: 12),
                  Text(_message!),
                ],
              ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('取消')),
          if (widget.url != null)
            TextButton(
                onPressed: _busy ? null : _browser, child: const Text('浏览器下载')),
          if (widget.android && widget.url != null)
            FilledButton(
                onPressed: _busy ? null : _install,
                child: Text(_apk == null ? '下载并安装' : '打开安装器')),
        ],
      );
}
