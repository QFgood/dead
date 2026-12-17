import 'package:flutter/foundation.dart';

import '../../../core/network/network_exceptions.dart';

@immutable
class SystemStats {
  const SystemStats({
    required this.cpuPercent,
    required this.cpuCores,
    required this.loadAvg,
    required this.memoryPercent,
    required this.memoryUsedBytes,
    required this.memoryTotalBytes,
    required this.uptimeSeconds,
  });

  final double cpuPercent, memoryPercent;
  final int cpuCores, memoryUsedBytes, memoryTotalBytes, uptimeSeconds;
  final double loadAvg;

  factory SystemStats.fromJson(Json json) {
    final load = json['loadAvg'];
    return SystemStats(
      cpuPercent: _percent(json['cpuPercent']),
      cpuCores: _nonnegativeInt(json['cpuCores']),
      loadAvg: _finite(load is List ? load.firstOrNull : load) ?? 0,
      memoryPercent: _percent(json['memoryPercent']),
      memoryUsedBytes: _nonnegativeInt(json['memoryUsedBytes']),
      memoryTotalBytes: _nonnegativeInt(json['memoryTotalBytes']),
      uptimeSeconds: _nonnegativeInt(json['uptimeSeconds']),
    );
  }

  static const historyLimit = 24;

  static List<SystemStats> append(
          List<SystemStats> history, SystemStats sample) =>
      List.unmodifiable([
        ...history.skip(history.length >= historyLimit
            ? history.length - historyLimit + 1
            : 0),
        sample,
      ]);

  static double? _finite(Object? value) {
    final number = value is num ? value.toDouble() : double.tryParse('$value');
    return number != null && number.isFinite ? number : null;
  }

  static double _percent(Object? value) {
    final number = _finite(value);
    if (number == null) {
      throw const FormatException('CPU or memory percentage is missing');
    }
    return number.clamp(0, 100);
  }

  static int _nonnegativeInt(Object? value) {
    final number = jsonInt(value) ?? 0;
    return number < 0 ? 0 : number;
  }
}
