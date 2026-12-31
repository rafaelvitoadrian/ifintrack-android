import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppTypography {
  static const family = 'PlusJakartaSans';
}

class AppColors {
  static const green900 = Color(0xFF144336);
  static const green700 = Color(0xFF186A54);
  static const green300 = Color(0xFFA5F2D6);
  static const heroMuted = Color(0xFFBBDECF);
  static const gold = Color(0xFFE5A93C);
  static const cream = Color(0xFFF8F7F2);
  static const amber = Color(0xFFF59E0B);
  static const orange = Color(0xFFB9470B);
  static const blue = Color(0xFF216083);
  static const blue900 = Color(0xFF154466);
  static const navy = Color(0xFF0B132B);
  static const bgLight = Color(0xFFFAF9F4);
  static const cardLight = Colors.white;
  static const lineLight = Color(0xFFE7E4DC);

  /// Tepi kolom isian: cukup kontras (3:1) tanpa lebih berat dari isinya.
  static const fieldLight = Color(0xFF858F89);
  static const fieldDark = Color(0xFF6B7BA8);
  static const textLight = Color(0xFF14251D);
  static const textMutedLight = Color(0xFF5B6862);
  static const bgDark = Color(0xFF070D1D);
  static const cardDark = Color(0xFF111C3D);
  static const cardDark2 = Color(0xFF1C2951);
  static const lineDark = Color(0xFF273766);
  static const textDark = Color(0xFFF8FAFC);
  static const textMutedDark = Color(0xFFA4B1CC);
  static const income = Color(0xFF176B50);
  static const incomeSoft = Color(0xFFE8F2EC);
  static const expense = Color(0xFFBA3526);
  static const expenseSoft = Color(0xFFFFE6E0);
  static const warn = Color(0xFF8A4900);
  static const info = Color(0xFF216083);

  // Category colors stay stable across the ledger and analytical charts.
  static const chips = <Color>[
    Color(0xFF186A54),
    Color(0xFFE5A93C),
    Color(0xFF216083),
    Color(0xFFBA3526),
    Color(0xFF72877D),
    Color(0xFF52A68A),
  ];
  static Color chipFor(String seed) {
    var hash = 0;
    for (final c in seed.codeUnits) {
      hash = (hash * 31 + c) & 0x7fffffff;
    }
    return chips[hash % chips.length];
  }
}

const kBrandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF194F40), AppColors.green900, Color(0xFF103B30)]);
const kHeroDarkGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.cardDark, AppColors.navy]);

class AppRadius {
  static const sm = 8.0, md = 12.0, lg = 16.0, xl = 24.0, pill = 999.0;
}

class AppSpace {
  static const xs = 4.0, sm = 8.0, md = 12.0, lg = 16.0, xl = 20.0, xxl = 28.0;
}

/// Gerak pendek dan searah tujuannya: umpan balik sentuh, sheet, isi baru.
/// Berpindah tab sengaja tidak dianimasikan karena dilakukan terus-menerus.
class AppMotion {
  static const press = Duration(milliseconds: 120);
  static const quick = Duration(milliseconds: 180);
  static const sheet = Duration(milliseconds: 280);
  static const grow = Duration(milliseconds: 640);
  static const easeOut = Cubic(.23, 1, .32, 1);
  static const easeSheet = Cubic(.32, .72, 0, 1);

  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.accessibleNavigationOf(context);
}

ThemeData _build(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final bg = dark ? AppColors.bgDark : AppColors.bgLight;
  final card = dark ? AppColors.cardDark : AppColors.cardLight;
  final line = dark ? AppColors.lineDark : AppColors.lineLight;
  final field = dark ? AppColors.fieldDark : AppColors.fieldLight;
  final text = dark ? AppColors.textDark : AppColors.textLight;
  final muted = dark ? AppColors.textMutedDark : AppColors.textMutedLight;
  final primary = dark ? AppColors.amber : AppColors.green900;
  final onPrimary = dark ? AppColors.navy : Colors.white;
  final scheme = ColorScheme.fromSeed(
          seedColor: AppColors.green900, brightness: brightness)
      .copyWith(
    primary: primary,
    onPrimary: onPrimary,
    primaryContainer: dark ? AppColors.cardDark2 : AppColors.incomeSoft,
    onPrimaryContainer: dark ? AppColors.green300 : AppColors.green900,
    secondary: AppColors.green300,
    onSecondary: AppColors.green900,
    secondaryContainer: dark ? AppColors.cardDark2 : AppColors.incomeSoft,
    onSecondaryContainer: dark ? AppColors.green300 : AppColors.green900,
    tertiary: dark ? AppColors.gold : AppColors.warn,
    onTertiary: dark ? AppColors.navy : Colors.white,
    error: dark ? const Color(0xFFFFA3AD) : AppColors.expense,
    onError: dark ? AppColors.navy : Colors.white,
    surface: bg,
    onSurface: text,
    surfaceContainerHighest:
        dark ? AppColors.cardDark2 : const Color(0xFFF2F1EB),
    onSurfaceVariant: muted,
    outline: muted,
    outlineVariant: line,
  );
  final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: AppTypography.family,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg);
  TextStyle type(double size, FontWeight weight,
          {Color? color, double height = 1.4}) =>
      TextStyle(
          fontFamily: AppTypography.family,
          fontSize: size,
          fontWeight: weight,
          color: color ?? text,
          height: height,
          // Jarak huruf bawaan Material terlalu renggang untuk Plus Jakarta Sans.
          letterSpacing: size >= 24 ? -.5 : 0);
  final focus = ButtonStyle(
      side: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.focused)
              ? BorderSide(color: muted, width: 2)
              : null));
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
        displaySmall: type(32, FontWeight.w800, height: 1.2),
        headlineMedium: type(28, FontWeight.w800, height: 1.25),
        headlineSmall: type(24, FontWeight.w700, height: 1.3),
        titleLarge: type(20, FontWeight.w700),
        titleMedium: type(16, FontWeight.w700),
        titleSmall: type(14, FontWeight.w600),
        bodyLarge: type(16, FontWeight.w400),
        bodyMedium: type(14, FontWeight.w400),
        bodySmall: type(12, FontWeight.w400, color: muted),
        labelLarge: type(14, FontWeight.w600),
        labelMedium: type(12, FontWeight.w600, color: muted),
        labelSmall: type(11, FontWeight.w600, color: muted)),
    appBarTheme: AppBarTheme(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: type(20, FontWeight.w700),
        iconTheme: IconThemeData(color: text, size: 22)),
    cardTheme: CardThemeData(
        color: card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            side: BorderSide(color: line))),
    dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: onPrimary,
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                textStyle: type(14, FontWeight.w700),
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md)))
            .merge(focus)
            .copyWith(
                side: WidgetStateProperty.resolveWith((states) =>
                    states.contains(WidgetState.focused)
                        ? BorderSide(color: onPrimary, width: 2)
                        : null))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
                foregroundColor: text,
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                textStyle: type(14, FontWeight.w600),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md)))
            .copyWith(
                side: WidgetStateProperty.resolveWith((states) => BorderSide(
                    color: states.contains(WidgetState.focused) ? text : field,
                    width: states.contains(WidgetState.focused) ? 2 : 1)))),
    textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
                foregroundColor: primary,
                minimumSize: const Size(48, 48),
                textStyle: type(14, FontWeight.w600))
            .merge(focus)),
    iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
                minimumSize: const Size(48, 48), foregroundColor: text)
            .merge(focus)),
    inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? AppColors.cardDark : Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        hintStyle: type(14, FontWeight.w400, color: muted),
        labelStyle: type(14, FontWeight.w600, color: muted),
        floatingLabelStyle: type(14, FontWeight.w600, color: primary),
        prefixIconColor: muted,
        suffixIconColor: muted,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            borderSide: BorderSide(color: field)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            borderSide: BorderSide(color: field)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            borderSide: BorderSide(color: primary, width: 2)),
        errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            borderSide: BorderSide(color: scheme.error)),
        helperStyle: type(12, FontWeight.w400, color: muted)),
    snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? AppColors.cardDark2 : AppColors.green900,
        contentTextStyle: type(14, FontWeight.w400, color: Colors.white),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md))),
    dialogTheme: DialogThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.xl)),
        titleTextStyle: type(20, FontWeight.w700),
        contentTextStyle: type(14, FontWeight.w400, color: muted)),
    bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(AppRadius.xl)))),
    navigationBarTheme: NavigationBarThemeData(
        backgroundColor: dark ? AppColors.navy : card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 76,
        indicatorColor: dark ? AppColors.amber : AppColors.green300,
        indicatorShape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) => type(
            11,
            states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w400,
            color: states.contains(WidgetState.selected) ? primary : muted)),
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
            size: 23,
            color: states.contains(WidgetState.selected)
                ? (dark ? AppColors.navy : AppColors.green900)
                : muted))),
    chipTheme: ChipThemeData(
        backgroundColor: dark ? AppColors.cardDark2 : const Color(0xFFF2F1EB),
        side: BorderSide.none,
        labelStyle: type(12, FontWeight.w600),
        secondaryLabelStyle: type(12, FontWeight.w600, color: onPrimary),
        selectedColor: primary,
        showCheckmark: false,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
    listTileTheme: ListTileThemeData(
        iconColor: muted,
        textColor: text,
        contentPadding: EdgeInsets.zero,
        minVerticalPadding: 10),
    progressIndicatorTheme:
        ProgressIndicatorThemeData(color: primary, linearTrackColor: line),
    switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? onPrimary : muted),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? primary : line)),
    dividerColor: line,
    splashFactory: InkRipple.splashFactory,
  );
}

ThemeData lightTheme() => _build(Brightness.light);
ThemeData darkTheme() => _build(Brightness.dark);
Color toneColor(BuildContext context, String tone) {
  final dark = isDarkMode(context);
  return switch (tone) {
    'success' || 'income' => dark ? const Color(0xFF57E1B3) : AppColors.income,
    'danger' ||
    'expense' ||
    'error' =>
      dark ? const Color(0xFFFFA3AD) : AppColors.expense,
    'warn' => dark ? AppColors.gold : AppColors.warn,
    'info' => dark ? const Color(0xFF9AC8EB) : AppColors.info,
    'primary' => Theme.of(context).colorScheme.primary,
    _ => Theme.of(context).colorScheme.onSurfaceVariant,
  };
}

Color readableTextColor(BuildContext context, Color color,
    {Color? background}) {
  final theme = Theme.of(context);
  final surface = background ??
      (isDarkMode(context)
          ? theme.cardTheme.color ?? theme.colorScheme.surface
          : theme.colorScheme.surface);
  double contrast(Color value) {
    final a = value.computeLuminance(), b = surface.computeLuminance();
    return a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
  }

  if (contrast(color) >= 4.5) return color;
  final target =
      surface.computeLuminance() > .179 ? Colors.black : Colors.white;
  var low = 0.0, high = 1.0;
  for (var i = 0; i < 10; i++) {
    final mid = (low + high) / 2;
    if (contrast(Color.lerp(color, target, mid)!) >= 4.5) {
      high = mid;
    } else {
      low = mid;
    }
  }
  return Color.lerp(color, target, high)!;
}

Color toneSoft(BuildContext context, String tone) =>
    toneColor(context, tone).withValues(alpha: isDarkMode(context) ? .16 : .09);

/// Jam dan ikon baterai: terang di latar gelap, gelap di latar terang.
SystemUiOverlayStyle statusBarOn(Brightness background) => SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarBrightness: background,
      statusBarIconBrightness: background == Brightness.dark
          ? Brightness.light
          : Brightness.dark,
    );

bool isDarkMode(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;
