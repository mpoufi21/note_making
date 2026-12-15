import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The logo's colours: black ink drawn on warm paper.
const kPaper = Color(0xFFF6F4F0);
const kInk = Color(0xFF1C1B19);

/// The app's looks, picked on the Profile tab.
enum Appearance {
  system,
  light,
  dark,
  pop;

  ThemeMode get themeMode => switch (this) {
    Appearance.system => ThemeMode.system,
    Appearance.light || Appearance.pop => ThemeMode.light,
    Appearance.dark => ThemeMode.dark,
  };
}

/// Ink text on the logo's paper, with terracotta as the main accent
/// (buttons, selected day, new-note button), sage for selections
/// (filters, tabs) and ochre as a third touch.
final paperScheme = _classic(Brightness.light);

/// The paper scheme turned around for dark mode.
final inkScheme = _classic(Brightness.dark);

/// "Girly pop": hot pink, violet and mint on blush.
final popScheme =
    ColorScheme.fromSeed(
      seedColor: const Color(0xFFD12673),
      dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
    ).copyWith(
      primary: const Color(0xFFD12673),
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFFFD3E6),
      onPrimaryContainer: const Color(0xFF5E0B36),
      secondary: const Color(0xFF7C4DEB),
      onSecondary: Colors.white,
      secondaryContainer: const Color(0xFFEADFFF),
      onSecondaryContainer: const Color(0xFF321870),
      tertiary: const Color(0xFF0B8A7C),
      onTertiary: Colors.white,
      tertiaryContainer: const Color(0xFFC8F4EA),
      onTertiaryContainer: const Color(0xFF00382F),
      surface: const Color(0xFFFFF1F7),
      onSurface: const Color(0xFF3B1033),
      onSurfaceVariant: const Color(0xFF7D4A6C),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFFFF9FC),
      surfaceContainer: const Color(0xFFFFE8F2),
      surfaceContainerHigh: const Color(0xFFFFDFED),
      surfaceContainerHighest: const Color(0xFFFBD5E7),
      outline: const Color(0xFFB07A9C),
      outlineVariant: const Color(0xFFF4C6DD),
    );

ColorScheme _classic(Brightness brightness) {
  final base = ColorScheme.fromSeed(
    seedColor: const Color(0xFF8C8373),
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.neutral,
  );
  return switch (brightness) {
    Brightness.light => base.copyWith(
      primary: const Color(0xFFB4593A),
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFF6D9CB),
      onPrimaryContainer: const Color(0xFF4A1D0E),
      secondary: const Color(0xFF5B7A5D),
      onSecondary: Colors.white,
      secondaryContainer: const Color(0xFFDAE5D4),
      onSecondaryContainer: const Color(0xFF1F3322),
      tertiary: const Color(0xFF94681A),
      onTertiary: Colors.white,
      tertiaryContainer: const Color(0xFFF3E3BF),
      onTertiaryContainer: const Color(0xFF3D2A05),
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
      primary: const Color(0xFFEFA587),
      onPrimary: const Color(0xFF4A1D0E),
      primaryContainer: const Color(0xFF6A3220),
      onPrimaryContainer: const Color(0xFFFFDBCB),
      secondary: const Color(0xFFB3CCAE),
      onSecondary: const Color(0xFF1F3322),
      secondaryContainer: const Color(0xFF34483A),
      onSecondaryContainer: const Color(0xFFD5E8CF),
      tertiary: const Color(0xFFE5C17A),
      onTertiary: const Color(0xFF3D2A05),
      tertiaryContainer: const Color(0xFF5A4314),
      onTertiaryContainer: const Color(0xFFFBE6BD),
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

ThemeData buildTheme(ColorScheme scheme) {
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
      height: 68,
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant.withValues(alpha: 0.5)),
  );
}

/// The chosen [Appearance], remembered on the device.
abstract final class ThemeController {
  static const _key = 'theme_mode';
  static final mode = ValueNotifier(Appearance.system);

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    mode.value = Appearance.values.asNameMap()[prefs.getString(_key)] ?? Appearance.system;
  }

  static Future<void> set(Appearance value) async {
    mode.value = value;
    await (await SharedPreferences.getInstance()).setString(_key, value.name);
  }
}
