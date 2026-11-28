import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// iOS system colours for light and dark. Keep UI on these instead of ad-hoc
/// hex values; event colours, brand buttons and the Home Screen widget
/// previews are the only exceptions.
///
/// [AppTheme] sets [isDark] from the system setting and rebuilds the tree
/// when it changes, so these read the current mode wherever they are used.
abstract final class AppColors {
  static bool isDark = false;
  static Color _p(int light, int dark) => Color(isDark ? dark : light);

  static Color get accent => _p(0xFF007AFF, 0xFF0A84FF);
  static Color get destructive => _p(0xFFFF3B30, 0xFFFF453A);
  static Color get label => _p(0xFF1C1C1E, 0xFFFFFFFF);
  static Color get secondaryLabel => _p(0xFF6C6C70, 0xFF98989F);
  static Color get tertiaryLabel => _p(0xFFA1A1A6, 0xFF636366);
  static Color get separator => _p(0xFFE5E5EA, 0xFF38383A);
  static Color get fill => _p(0xFFEFEFF4, 0xFF2C2C2E);
  static Color get groupedBackground => _p(0xFFF2F2F7, 0xFF000000);
  static Color get surface => _p(0xFFFFFFFF, 0xFF1C1C1E);

  /// Raised controls on [surface] (text fields, chips).
  static Color get elevated => _p(0xFFFFFFFF, 0xFF2C2C2E);

  /// Tinted backgrounds behind accent content.
  static Color get accentSoft => _p(0xFFEAF2FF, 0xFF0B2A4D);

  /// Empty 24-hour track of the day dial.
  static Color get track => _p(0xFFF0F0F4, 0xFF2C2C2E);

  /// Text on accent/destructive/event fills.
  static const onColor = Color(0xFFFFFFFF);

  static Color get shadow => _p(0x181C1C1E, 0x40000000);
}

/// Three radii only: controls, grouped rows, sheets.
abstract final class AppRadius {
  static const small = 8.0;
  static const card = 12.0;
  static const sheet = 16.0;
}

/// Follows the system light/dark setting. Place inside MaterialApp.builder.
class AppTheme extends StatefulWidget {
  const AppTheme({
    super.key,
    required this.child,
    this.mode = ThemeMode.system,
    this.onDarkChanged,
  });
  final Widget child;

  /// Told the effective mode on first build and whenever it changes, for
  /// native UI that Flutter does not draw.
  final ValueChanged<bool>? onDarkChanged;

  /// Must match the MaterialApp's themeMode.
  final ThemeMode mode;

  static ThemeData data(Brightness brightness, {String? fontFamily}) {
    final dark = brightness == Brightness.dark;
    final label = Color(dark ? 0xFFFFFFFF : 0xFF1C1C1E);
    final accent = Color(dark ? 0xFF0A84FF : 0xFF007AFF);
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: fontFamily,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        brightness: brightness,
        primary: accent,
        surface: Color(dark ? 0xFF1C1C1E : 0xFFFFFFFF),
        onSurface: label,
      ),
      textTheme: const TextTheme(
        bodyLarge: TextStyle(fontSize: 17, letterSpacing: -0.35),
        bodyMedium: TextStyle(fontSize: 15, letterSpacing: -0.2),
        bodySmall: TextStyle(fontSize: 13, letterSpacing: -0.08),
        titleLarge: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.26,
        ),
        titleMedium: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
        ),
        titleSmall: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          letterSpacing: -0.2,
        ),
        labelLarge: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w500,
          letterSpacing: -0.3,
        ),
      ).apply(bodyColor: label, displayColor: label),
      cupertinoOverrideTheme: CupertinoThemeData(
        brightness: brightness,
        primaryColor: accent,
        textTheme: CupertinoTextThemeData(
          textStyle: TextStyle(
            fontFamily: fontFamily,
            fontSize: 17,
            color: label,
          ),
        ),
      ),
      scaffoldBackgroundColor: Colors.transparent,
      dividerColor: Color(dark ? 0xFF38383A : 0xFFE5E5EA),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: Color(dark ? 0xFF2C2C2E : 0xFF1C1C1E),
        actionTextColor: Color(dark ? 0xFF0A84FF : 0xFF64A8FF),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        systemOverlayStyle: dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        scrolledUnderElevation: 0,
        foregroundColor: label,
      ),
    );
  }

  @override
  State<AppTheme> createState() => _AppThemeState();
}

class _AppThemeState extends State<AppTheme> {
  bool? _dark;

  @override
  Widget build(BuildContext context) {
    final dark = switch (widget.mode) {
      ThemeMode.light => false,
      ThemeMode.dark => true,
      ThemeMode.system =>
        MediaQuery.platformBrightnessOf(context) == Brightness.dark,
    };
    if (_dark != null && _dark != dark) {
      // Tokens are plain getters, so widgets that do not otherwise depend on
      // the theme must rebuild to pick up the new values.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        void mark(Element e) {
          e.markNeedsBuild();
          e.visitChildren(mark);
        }

        WidgetsBinding.instance.rootElement?.visitChildren(mark);
      });
    }
    if (_dark != dark) widget.onDarkChanged?.call(dark);
    _dark = dark;
    AppColors.isDark = dark;
    return widget.child;
  }
}
