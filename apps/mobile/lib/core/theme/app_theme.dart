import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'accent.dart';
import 'system_overlays.dart';

abstract final class AppTheme {
  static final light = forAccent(Brightness.light, Accent.blue);
  static final dark = forAccent(Brightness.dark, Accent.blue);
  static final _themes = <(Brightness, Accent), ThemeData>{};
  static ThemeData forAccent(Brightness brightness, Accent accent) => _themes
      .putIfAbsent((brightness, accent), () => _build(brightness, accent));

  static ThemeData _build(Brightness brightness, Accent accent) {
    final colors =
        brightness == Brightness.dark ? AppColors.dark : AppColors.light;
    final dark = brightness == Brightness.dark;
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent.seed,
        dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
        brightness: brightness,
      ).copyWith(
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
    const capsule = ButtonStyle(
      splashFactory: NoSplash.splashFactory,
      minimumSize: WidgetStatePropertyAll(Size(44, 44)),
      shape: WidgetStatePropertyAll(StadiumBorder()),
      textStyle: WidgetStatePropertyAll(TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
    );
    return base.copyWith(
      splashFactory: NoSplash.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: colors.bgCanvas,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        actionsPadding: const EdgeInsetsDirectional.only(end: 10),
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
        clipBehavior: Clip.hardEdge,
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
      filledButtonTheme: const FilledButtonThemeData(style: capsule),
      outlinedButtonTheme: const OutlinedButtonThemeData(style: capsule),
      textButtonTheme: const TextButtonThemeData(style: capsule),
      iconButtonTheme: const IconButtonThemeData(style: capsule),
      chipTheme: base.chipTheme.copyWith(shape: const StadiumBorder()),
    );
  }
}
