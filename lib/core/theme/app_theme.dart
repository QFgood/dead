import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'system_overlays.dart';

abstract final class AppTheme {
  static final light = _build(Brightness.light, AppColors.light);
  static final dark = _build(Brightness.dark, AppColors.dark);

  static ThemeData _build(Brightness brightness, AppColors colors) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: ColorScheme.fromSeed(
        seedColor: colors.primary,
        brightness: brightness,
      ).copyWith(
        primary: colors.primary,
        onPrimary: brightness == Brightness.dark
            ? const Color(0xFF06132B)
            : Colors.white,
        surface: colors.bgSurface,
        onSurface: colors.textPrimary,
        onSurfaceVariant: colors.textSecondary,
        outlineVariant: colors.borderSubtle,
        error: colors.statusError,
      ),
      scaffoldBackgroundColor: Colors.transparent,
    );
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: colors.borderSubtle),
    );
    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: colors.bgCanvas,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: dockDeskOverlays(brightness),
      ),
      textTheme: base.textTheme
          .apply(
            bodyColor: colors.textPrimary,
            displayColor: colors.textPrimary,
          )
          .copyWith(
            titleLarge: base.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            titleMedium: base.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
            bodyMedium: base.textTheme.bodyMedium?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
      cardTheme: CardThemeData(
        margin: EdgeInsets.zero,
        color: colors.bgSurface,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.borderSubtle),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xF0242C40),
        contentTextStyle: const TextStyle(color: Color(0xFFF1F5FF)),
        actionTextColor: const Color(0xFFAAC8FF),
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0x44FFFFFF)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.bgSurface,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.bgSurfaceElevated,
        border: inputBorder,
        enabledBorder: inputBorder,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          minimumSize: const Size(0, 46),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(shape: const StadiumBorder()),
    );
  }
}
