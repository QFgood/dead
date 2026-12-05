import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/network/network_exceptions.dart';
import '../../data/app_update.dart';
import '../../data/app_update_controller.dart';

Future<void> showAppUpdate(
    BuildContext context, WidgetRef ref, AvailableAppUpdate update,
    {required bool automatic}) async {
  final controller = ref.read(appUpdateControllerProvider.notifier);
  final client = ref.read(appUpdateClientProvider);
  await controller.present(update, automatic: automatic, show: () async {
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    var arm64 = false;
    if (android) {
      try {
        arm64 = await client.supportsArm64();
      } on PlatformException {
        // The universal APK is also compatible with ARM64.
      } on MissingPluginException {
        // Some hosts cannot report their platform ABI.
      }
    }
    if (!context.mounted) return;
    final url = update.release.apk(supportsArm64: arm64);
    final relay = ref.read(dockgeUpdateRelayProvider);
    final relayUrl = update.release.relayPaths[url];
    await showDialog<void>(
      context: context,
      builder: (_) => _UpdateDialog(
        update: update,
        url: url,
        relay: relay,
        relayUrl: relayUrl,
        android: android,
        client: client,
        onSkip: () => controller.skip(update.release.version),
      ),
    );
  });
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({
    required this.update,
    required this.onSkip,
    required this.url,
    required this.relay,
    required this.relayUrl,
    required this.android,
    required this.client,
  });

  final AvailableAppUpdate update;
  final Future<void> Function() onSkip;
  final Uri? url, relayUrl;
  final AppUpdateRelay? relay;
  final bool android;
  final AppUpdateClient client;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  final _cancel = CancelToken();
  File? _apk;
  double? _progress;
  final _transfer = Stopwatch();
  String? _speed;
  bool? _usingRelay;
  String? _message, _downloadFallbackReason;
  bool _busy = false, _downloading = false;

  String get _sourceLabel {
    if (_usingRelay ??
        (widget.relay != null &&
            widget.relayUrl?.origin == widget.relay?.base.origin)) {
      return '通过 Dockge 节点中转';
    }
    final reason = _downloadFallbackReason ??
        widget.update.release.relayFallbackReason ??
        (widget.relay != null ? '没有当前设备可用的中转地址' : null);
    return reason == null
        ? '通过 GitHub 直连'
        : 'Dockge 中转不可用（$reason），已自动回退 GitHub 直连';
  }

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
      _speed = null;
      _message = null;
      if (_apk == null) _downloadFallbackReason = null;
    });
    try {
      _apk ??= await widget.client.downloadWithRelay(url,
          relay: widget.relay,
          relayUrl: widget.relayUrl,
          onRelayFallback: (reason) {
            if (mounted) setState(() => _downloadFallbackReason = reason);
          },
          cancel: _cancel,
          onSourceChanged: (relayed) {
            _transfer
              ..reset()
              ..start();
            if (mounted) {
              setState(() {
                _usingRelay = relayed;
                _progress = null;
                _speed = null;
              });
            }
          },
          onProgress: (received, total) {
            if (!mounted) return;
            final seconds = _transfer.elapsedMilliseconds / 1000;
            setState(() {
              _progress = total > 0 ? (received / total).clamp(0.0, 1.0) : null;
              if (seconds >= 0.2) {
                final kib = received / seconds / 1024;
                _speed = kib >= 1024
                    ? '${(kib / 1024).toStringAsFixed(1)} MiB/s'
                    : '${kib.toStringAsFixed(0)} KiB/s';
              }
            });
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
            : appUpdateErrorDetails(error));
      }
    } finally {
      _transfer.stop();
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

  Future<void> _skip() async {
    setState(() => _busy = true);
    try {
      await widget.onSkip();
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _message = NetworkException.describeRequest(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: const Color(0xFF151517),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: Color(0x1AFFFFFF)),
        ),
        title: const Text('发现新版本', style: TextStyle(color: Colors.white)),
        content: DefaultTextStyle.merge(
          style: const TextStyle(color: Color(0xFFD1D5DB)),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _VersionBadge('v${widget.update.installed}'),
                    const Icon(Icons.arrow_forward_rounded,
                        size: 16, color: Color(0xFFD1D5DB)),
                    _VersionBadge('v${widget.update.release.version}',
                        latest: true),
                  ],
                ),
                const SizedBox(height: 16),
                Flexible(
                  child: SingleChildScrollView(
                    child:
                        Text(_formatReleaseNotes(widget.update.release.notes)),
                  ),
                ),
                if (widget.url == null) const Text('此版本没有适合设备的 APK。'),
                if (widget.url != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _sourceLabel,
                    style:
                        const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
                  ),
                ],
                if (_downloading) ...[
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                      value: _progress, semanticsLabel: 'APK 下载进度'),
                  Text(_progress == null
                      ? '正在下载…'
                      : '已下载 ${(_progress! * 100).floor()}%'
                          '${_speed == null ? '' : ' · $_speed'}'),
                ],
                if (_message != null) ...[
                  const SizedBox(height: 12),
                  Text(_message!),
                ],
              ]),
        ),
        actions: [
          TextButton(
              style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF9CA3AF)),
              onPressed: _busy ? null : _skip,
              child: const Text('跳过此版本')),
          TextButton(
              style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFD1D5DB)),
              onPressed: () => Navigator.pop(context),
              child: const Text('稍后再说')),
          if (widget.url != null)
            TextButton(
                style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF93C5FD)),
                onPressed: _busy ? null : _browser,
                child: const Text('浏览器下载')),
          if (widget.android && widget.url != null)
            FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF3B82F6),
                  foregroundColor: const Color(0xFF071421),
                ),
                onPressed: _busy ? null : _install,
                child: Text(_apk == null ? '立即更新' : '打开安装器')),
        ],
      );
}

String _formatReleaseNotes(String notes) {
  if (notes.isEmpty) return '此版本没有更新日志。';
  return notes
      .replaceAll(RegExp(r'^ {0,3}#{1,6}[ \t]+', multiLine: true), '')
      .replaceAllMapped(RegExp(r'\*\*([^*\n]+)\*\*'), (match) => match[1]!)
      .replaceAll(RegExp(r'^[ \t]*[-*][ \t]+', multiLine: true), '• ')
      .replaceAllMapped(
          RegExp(r'\[([^\]\n]+)\]\(https?://[^)\n]+\)'), (match) => match[1]!);
}

class _VersionBadge extends StatelessWidget {
  const _VersionBadge(this.label, {this.latest = false});

  final String label;
  final bool latest;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: latest ? const Color(0xFF172C4E) : const Color(0xFF232326),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Text(label,
              style: TextStyle(
                  color: latest
                      ? const Color(0xFF93C5FD)
                      : const Color(0xFFD1D5DB),
                  fontWeight: FontWeight.w600)),
        ),
      );
}
