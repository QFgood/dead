import 'package:flutter/material.dart';

@immutable
class AppColors {
  const AppColors({
    required this.bgCanvas,
    required this.bgSurface,
    required this.bgSurfaceElevated,
    required this.borderSubtle,
    required this.primary,
    required this.textPrimary,
    required this.textSecondary,
    required this.statusRunning,
    required this.statusWarning,
    required this.statusError,
  });

  final Color bgCanvas, bgSurface, bgSurfaceElevated, borderSubtle, primary;
  final Color textPrimary,
      textSecondary,
      statusRunning,
      statusWarning,
      statusError;

  static const light = AppColors(
    bgCanvas: Color(0xFFF4F6F9),
    bgSurface: Color(0xFFFFFFFF),
    bgSurfaceElevated: Color(0xFFF8FAFC),
    borderSubtle: Color(0xFFE5E9F0),
    primary: Color(0xFF2563EB),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF64748B),
    statusRunning: Color(0xFF10B981),
    statusWarning: Color(0xFFF59E0B),
    statusError: Color(0xFFEF4444),
  );

  static const dark = AppColors(
    bgCanvas: Color(0xFF0E1117),
    bgSurface: Color(0xFF161B22),
    bgSurfaceElevated: Color(0xFF1F2630),
    borderSubtle: Color(0xFF2A323E),
    primary: Color(0xFF3B82F6),
    textPrimary: Color(0xFFF1F5F9),
    textSecondary: Color(0xFF94A3B8),
    statusRunning: Color(0xFF34D399),
    statusWarning: Color(0xFFFBBF24),
    statusError: Color(0xFFF87171),
  );

  static AppColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}
