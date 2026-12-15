import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The logo's colours: black ink drawn on warm paper.
const kPaper = Color(0xFFF6F4F0);
const kInk = Color(0xFF1C1B19);

/// Light mode is ink on paper; dark mode turns it around. Everything else
/// (chips, menus, dialogs) gets warm greys from the same paper tone.
ColorScheme _scheme(Brightness brightness) {
  final base = ColorScheme.fromSeed(
    seedColor: const Color(0xFF8C8373),
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.neutral,
  );
  return switch (brightness) {
    Brightness.light => base.copyWith(
      primary: kInk,
      onPrimary: kPaper,
      primaryContainer: const Color(0xFFE6E1D7),
      onPrimaryContainer: kInk,
      secondaryContainer: const Color(0xFFE6E1D7),
      onSecondaryContainer: kInk,
      surface: kPaper,
      onSurface: kInk,
      surfaceContainerLowest: const Color(0xFFFFFFFF),
      surfaceContainerLow: const Color(0xFFFCFBF8),
      surfaceContainer: const Color(0xFFF0EDE7),
      surfaceContainerHigh: const Color(0xFFEAE6DF),
      surfaceContainerHighest: const Color(0xFFE4DFD6),
      outlineVariant: const Color(0xFFDDD8CE),
    ),
    Brightness.dark => base.copyWith(
      primary: kPaper,
      onPrimary: kInk,
      primaryContainer: const Color(0xFF3B3934),
      onPrimaryContainer: kPaper,
      secondaryContainer: const Color(0xFF3B3934),
      onSecondaryContainer: kPaper,
      surface: const Color(0xFF1A1917),
      onSurface: const Color(0xFFEDEAE4),
      surfaceContainerLowest: const Color(0xFF141311),
      surfaceContainerLow: const Color(0xFF211F1D),
      surfaceContainer: const Color(0xFF252321),
      surfaceContainerHigh: const Color(0xFF2E2C29),
      surfaceContainerHighest: const Color(0xFF383633),
      outlineVariant: const Color(0xFF45423D),
    ),
  };
}

ThemeData buildTheme(Brightness brightness) {
  final scheme = _scheme(brightness);
  final radius = BorderRadius.circular(14);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    visualDensity: VisualDensity.standard,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
        letterSpacing: -0.2,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
      border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: scheme.primary, width: 1.6),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 50),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 46),
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      side: BorderSide(color: scheme.outlineVariant),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    snackBarTheme: SnackBarThemeData(shape: RoundedRectangleBorder(borderRadius: radius)),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(showDragHandle: true),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.primaryContainer,
      height: 68,
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant.withValues(alpha: 0.5)),
  );
}

/// Light / dark / system preference, remembered on the device.
abstract final class ThemeController {
  static const _key = 'theme_mode';
  static final mode = ValueNotifier(ThemeMode.system);

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    mode.value = ThemeMode.values.asNameMap()[prefs.getString(_key)] ?? ThemeMode.system;
  }

  static Future<void> set(ThemeMode value) async {
    mode.value = value;
    await (await SharedPreferences.getInstance()).setString(_key, value.name);
  }
}
