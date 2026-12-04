import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'system_overlays.dart';

abstract final class AppTheme {
  static final light = _build(Brightness.light, AppColors.light);
  static final dark = _build(Brightness.dark, AppColors.dark);

  static ThemeData _build(Brightness brightness, AppColors colors) {
    final dark = brightness == Brightness.dark;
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
      scaffoldBackgroundColor: colors.bgCanvas,
    );
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(999),
      borderSide: BorderSide(
          color: dark ? const Color(0x1AFFFFFF) : colors.borderSubtle),
    );
    return base.copyWith(
      appBarTheme: AppBarTheme(
        backgroundColor: colors.bgCanvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        actionsPadding: const EdgeInsets.only(right: 12),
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
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: colors.borderSubtle),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF1A1A1E),
        contentTextStyle: const TextStyle(color: Color(0xFFF1F5FF)),
        actionTextColor: const Color(0xFFAAC8FF),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0x1FFFFFFF)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.bgSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: colors.borderSubtle),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.bgSurface,
        surfaceTintColor: Colors.transparent,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.bgSurface,
        surfaceTintColor: Colors.transparent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? const Color(0xFF121214) : colors.bgSurface,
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
