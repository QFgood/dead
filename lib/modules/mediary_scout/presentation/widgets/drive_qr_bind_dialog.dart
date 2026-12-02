import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/network/network_exceptions.dart';
import '../../data/models/scout_config.dart';
import '../../data/scout_api_client.dart';

class DriveQrBindDialog extends StatefulWidget {
  const DriveQrBindDialog(
      {super.key, required this.client, required this.brand});
  final ScoutClient client;
  final DriveBrand brand;

  @override
  State<DriveQrBindDialog> createState() => _DriveQrBindDialogState();
}

class _DriveQrBindDialogState extends State<DriveQrBindDialog> {
  ScoutQrSession? _session;
  Timer? _timer;
  Object? _error;
  bool _polling = false, _confirming = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    _timer?.cancel();
    final generation = ++_generation;
    setState(() {
      _session = null;
      _error = null;
      _polling = false;
      _confirming = false;
    });
    try {
      final session = await widget.client.startQr(widget.brand);
      if (!mounted || generation != _generation) return;
      setState(() => _session = session);
      _schedule();
    } catch (error) {
      if (mounted && generation == _generation) setState(() => _error = error);
    }
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 2), _poll);
  }

  Future<void> _poll() async {
    final session = _session;
    if (session == null || _polling || _confirming) return;
    _polling = true;
    final generation = _generation;
    try {
      final next = await widget.client.pollQr(session);
      if (!mounted || generation != _generation) return;
      setState(() => _session = next);
      switch (next.status) {
        case 'confirmed':
          setState(() => _confirming = true);
          await widget.client.confirmQr(next);
          if (mounted && generation == _generation) {
            Navigator.pop(context, true);
          }
        case 'expired' || 'canceled':
          break;
        default:
          _schedule();
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() {
          _error = error;
          _confirming = false;
        });
      }
    } finally {
      if (generation == _generation) _polling = false;
    }
  }

  void _simulate(String status) {
    setState(() => _session = _session?.copyWith(status: status));
    if (status == 'confirmed') {
      _timer?.cancel();
      _poll();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final terminal =
        session?.status == 'expired' || session?.status == 'canceled';
    final label = _confirming
        ? '正在保存绑定…'
        : switch (session?.status) {
            'scanned' => '已扫码，请在手机上确认',
            'expired' => '二维码已过期',
            'canceled' => '扫码已取消',
            _ => '使用${widget.brand.label}客户端扫码',
          };
    return AlertDialog(
      title: Text('绑定${widget.brand.label}'),
      content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (_error != null)
          Text(NetworkException.describe(_error!))
        else if (session == null)
          const Padding(
              padding: EdgeInsets.all(20), child: CircularProgressIndicator())
        else ...[
          Image.memory(session.image,
              width: 184,
              height: 184,
              errorBuilder: (context, error, trace) =>
                  const Text('无法显示二维码，请重新获取。')),
          const SizedBox(height: 12),
          Text(label, textAlign: TextAlign.center),
          if (widget.client.isMock && !_confirming && !terminal)
            TextButton(
                onPressed: () => _simulate(
                    session.status == 'scanned' ? 'confirmed' : 'scanned'),
                child: Text(session.status == 'scanned' ? '模拟确认' : '模拟扫码')),
        ],
      ])),
      actions: [
        if (terminal || _error != null)
          TextButton(onPressed: _start, child: const Text('重新获取')),
        TextButton(
            onPressed: _confirming ? null : () => Navigator.pop(context, false),
            child: const Text('关闭')),
      ],
    );
  }
}
