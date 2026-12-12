import 'package:material_ui/material_ui.dart';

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
    bgCanvas: Color(0xFF000000),
    bgSurface: Color(0xFF151517),
    bgSurfaceElevated: Color(0xFF1C1C20),
    borderSubtle: Color(0x14FFFFFF),
    primary: Color(0xFF3B82F6),
    textPrimary: Color(0xFFF4F4F5),
    textSecondary: Color(0xFFA1A1A6),
    statusRunning: Color(0xFF22C55E),
    statusWarning: Color(0xFFFBBF24),
    statusError: Color(0xFFF87171),
  );

  static AppColors of(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.brightness == Brightness.dark ? dark : light;
    return AppColors(
        bgCanvas: base.bgCanvas,
        bgSurface: base.bgSurface,
        bgSurfaceElevated: base.bgSurfaceElevated,
        borderSubtle: base.borderSubtle,
        primary: theme.colorScheme.primary,
        textPrimary: base.textPrimary,
        textSecondary: base.textSecondary,
        statusRunning: base.statusRunning,
        statusError: base.statusError,
        statusWarning: base.statusWarning);
  }
}
