import 'dart:math';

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

/// "Girly pop": hot pink, violet and mint on dusty rose. The page background
/// itself is [popStyle]'s gradient with sparkles.
final popScheme =
    ColorScheme.fromSeed(
      seedColor: const Color(0xFFD12673),
      dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
    ).copyWith(
      primary: const Color(0xFFD12673),
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFF9C6DD),
      onPrimaryContainer: const Color(0xFF5E0B36),
      secondary: const Color(0xFF7C4DEB),
      onSecondary: Colors.white,
      secondaryContainer: const Color(0xFFE2D2FB),
      onSecondaryContainer: const Color(0xFF321870),
      tertiary: const Color(0xFF0B8A7C),
      onTertiary: Colors.white,
      tertiaryContainer: const Color(0xFFBFEDE2),
      onTertiaryContainer: const Color(0xFF00382F),
      surface: const Color(0xFFF4D6E3),
      onSurface: const Color(0xFF3B1033),
      onSurfaceVariant: const Color(0xFF6B3A5A),
      surfaceContainerLowest: const Color(0xFFFFF6FA),
      surfaceContainerLow: const Color(0xFFFCEAF2),
      surfaceContainer: const Color(0xFFF5D3E2),
      surfaceContainerHigh: const Color(0xFFF8DFEA),
      surfaceContainerHighest: const Color(0xFFF0CADB),
      outline: const Color(0xFFA8718F),
      outlineVariant: const Color(0xFFE3B3C9),
    );

/// The Girly pop extras: a pastel gradient with sparkles behind every page,
/// and a pink-to-violet gradient on the main buttons and the selected day.
const popStyle = PopStyle(
  backdrop: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF3C6DA), Color(0xFFE4CCF1), Color(0xFFF6D3C6)],
  ),
  accent: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFD12673), Color(0xFF8B4FE6)],
  ),
);

class PopStyle extends ThemeExtension<PopStyle> {
  const PopStyle({required this.backdrop, required this.accent});

  final Gradient backdrop;
  final Gradient accent;

  @override
  PopStyle copyWith({Gradient? backdrop, Gradient? accent}) =>
      PopStyle(backdrop: backdrop ?? this.backdrop, accent: accent ?? this.accent);

  @override
  PopStyle lerp(PopStyle? other, double t) => other == null || t < 0.5 ? this : other;
}

/// [PopStyle.backdrop] with sparkles scattered over it, behind [child].
class PopBackdrop extends StatelessWidget {
  const PopBackdrop({super.key, required this.style, required this.child});

  final PopStyle style;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(gradient: style.backdrop),
      child: CustomPaint(
        painter: const _SparklePainter(),
        isComplex: true,
        child: RepaintBoundary(child: child),
      ),
    );
  }
}

class _SparklePainter extends CustomPainter {
  const _SparklePainter();

  static const _colors = [
    Color(0xD9FFFFFF),
    Color(0x73E0307F),
    Color(0x668B4FE6),
    Color(0x99F2B84B),
  ];

  /// Fixed positions (fractions of the page) so sparkles stay put.
  static final _sparkles = () {
    final random = Random(2026);
    return [
      for (var i = 0; i < 44; i++)
        (
          x: random.nextDouble(),
          y: random.nextDouble(),
          radius: 4 + random.nextDouble() * 9,
          color: _colors[i % _colors.length],
        ),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final s in _sparkles) {
      final c = Offset(s.x * size.width, s.y * size.height);
      final r = s.radius;
      paint.color = s.color;
      canvas.drawPath(
        Path()
          ..moveTo(c.dx, c.dy - r)
          ..quadraticBezierTo(c.dx, c.dy, c.dx + r * 0.7, c.dy)
          ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
          ..quadraticBezierTo(c.dx, c.dy, c.dx - r * 0.7, c.dy)
          ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
          ..close(),
        paint,
      );
      // A dot beside each sparkle, like glitter.
      canvas.drawCircle(c + Offset(r * 1.4, -r * 1.1), r * 0.16 + 0.6, paint);
    }
  }

  @override
  bool shouldRepaint(_SparklePainter oldDelegate) => false;
}

/// Wraps each page in [PopBackdrop] inside the platform's usual transition,
/// so every page carries its own background while sliding in or out.
class _PopPageTransitions extends PageTransitionsBuilder {
  const _PopPageTransitions(this.inner, this.style);

  final PageTransitionsBuilder inner;
  final PopStyle style;

  @override
  Duration get transitionDuration => inner.transitionDuration;

  @override
  Duration get reverseTransitionDuration => inner.reverseTransitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition => inner.delegatedTransition;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => inner.buildTransitions(
    route,
    context,
    animation,
    secondaryAnimation,
    PopBackdrop(style: style, child: child),
  );
}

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

/// With [pop], pages are see-through over [PopBackdrop] and bars and cards
/// let the gradient show a little.
ThemeData buildTheme(ColorScheme scheme, {PopStyle? pop}) {
  final radius = BorderRadius.circular(14);
  final page = pop == null ? scheme.surface : Colors.transparent;
  final bar = scheme.surfaceContainer.withValues(alpha: pop == null ? 1 : 0.6);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: page,
    visualDensity: VisualDensity.standard,
    extensions: [if (pop != null) pop],
    pageTransitionsTheme: pop == null
        ? null
        : PageTransitionsTheme(
            builders: {
              for (final platform in TargetPlatform.values)
                platform: _PopPageTransitions(
                  const PageTransitionsTheme().builders[platform] ??
                      const ZoomPageTransitionsBuilder(),
                  pop,
                ),
            },
          ),
    appBarTheme: AppBarTheme(
      backgroundColor: page,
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
      color: scheme.surfaceContainerLow.withValues(alpha: pop == null ? 1 : 0.82),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: pop == null
          ? scheme.surfaceContainerHighest.withValues(alpha: 0.55)
          : scheme.surfaceContainerLowest.withValues(alpha: 0.7),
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
        backgroundBuilder: pop == null
            ? null
            : (context, states, child) => Ink(
                decoration: states.contains(WidgetState.disabled)
                    ? null
                    : BoxDecoration(gradient: pop.accent, borderRadius: radius),
                child: child,
              ),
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
    navigationBarTheme: NavigationBarThemeData(backgroundColor: bar, height: 68),
    navigationRailTheme: NavigationRailThemeData(backgroundColor: bar),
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
