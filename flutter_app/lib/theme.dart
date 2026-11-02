/// theme.dart - Design system hasil migrasi visual dari folder `referensi/`.
///
/// Sumber token:
///   - iFintract.jpeg : #154734 (primary), #2E8B6F (secondary), #A7C9B8 (accent),
///                      #E7C377 (accent 2), #F8F7F2 (background), Poppins.
///   - palete.jpeg    : #FEF6E7 (cream), #F0A315 (amber), #DA6D09 (orange),
///                      #216083 (blue), #154466 (dark blue), #062540 (navy).
///   - Fintrack showcase: kartu putih radius besar + shadow lembut, tombol pill,
///                      chip kategori bulat berwarna, donut chart, bottom nav 5 tab.
///
/// Mode gelap memakai navy (#0A1219) dengan aksen amber — persis kolom kanan
/// showcase Fintrack.
library;

import 'package:flutter/material.dart';

// ---------------------------------------------------------------- palette ---

class AppColors {
  // Brand (iFintract)
  static const green900 = Color(0xFF154734);
  static const green700 = Color(0xFF2E8B6F);
  static const green300 = Color(0xFFA7C9B8);
  static const gold = Color(0xFFE7C377);

  // Extended (palete.jpeg)
  static const cream = Color(0xFFFEF6E7);
  static const amber = Color(0xFFF0A315);
  static const orange = Color(0xFFDA6D09);
  static const blue = Color(0xFF216083);
  static const blue900 = Color(0xFF154466);
  static const navy = Color(0xFF062540);

  // Light surface
  static const bgLight = Color(0xFFF8F7F2);
  static const cardLight = Color(0xFFFFFFFF);
  static const lineLight = Color(0xFFE9E5D9);
  static const textLight = Color(0xFF14251D);
  static const textMutedLight = Color(0xFF6B7A73);

  // Dark surface (kolom kanan showcase)
  static const bgDark = Color(0xFF0A1219);
  static const cardDark = Color(0xFF121C24);
  static const cardDark2 = Color(0xFF18242E);
  static const lineDark = Color(0xFF243440);
  static const textDark = Color(0xFFF2EFE6);
  static const textMutedDark = Color(0xFF93A3AE);

  // Semantic
  static const income = Color(0xFF2E8B6F);
  static const incomeSoft = Color(0xFFE3F2EC);
  static const expense = Color(0xFFD95C4A);
  static const expenseSoft = Color(0xFFFCE9E5);
  static const warn = Color(0xFFDA6D09);
  static const info = Color(0xFF216083);

  // Palet chip kategori (rotasi) — mengikuti chip warna di showcase.
  static const chips = <Color>[
    Color(0xFF2E8B6F),
    Color(0xFFF0A315),
    Color(0xFF216083),
    Color(0xFFD95C4A),
    Color(0xFF7A5AF8),
    Color(0xFF12A594),
    Color(0xFFDA6D09),
    Color(0xFF5D6B7A),
  ];

  static Color chipFor(String seed) {
    if (seed.isEmpty) return chips.first;
    var h = 0;
    for (final c in seed.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return chips[h % chips.length];
  }
}

// -------------------------------------------------------------- gradients ---

const kBrandGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF1C5C43), Color(0xFF154734), Color(0xFF0E3325)],
);

const kAmberGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFFF6B93B), Color(0xFFF0A315), Color(0xFFDA6D09)],
);

const kHeroDarkGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF1A2C36), Color(0xFF12202A), Color(0xFF0E1A22)],
);

// ------------------------------------------------------------------ theme ---

class AppRadius {
  static const sm = 10.0;
  static const md = 16.0;
  static const lg = 22.0;
  static const xl = 28.0;
  static const pill = 999.0;
}

class AppSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 28.0;
}

ThemeData _build({
  required Brightness brightness,
  required Color bg,
  required Color card,
  required Color line,
  required Color text,
  required Color muted,
  required Color primary,
  required Color onPrimary,
  required Color secondary,
}) {
  final isDark = brightness == Brightness.dark;
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: 'Poppins',
    scaffoldBackgroundColor: bg,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: primary,
      onPrimary: onPrimary,
      primaryContainer:
          isDark ? const Color(0xFF1E2E28) : const Color(0xFFE3F2EC),
      onPrimaryContainer: isDark ? const Color(0xFFA7C9B8) : AppColors.green900,
      secondary: secondary,
      onSecondary: Colors.white,
      secondaryContainer: isDark ? const Color(0xFF2A2416) : AppColors.cream,
      onSecondaryContainer: isDark ? AppColors.gold : AppColors.orange,
      tertiary: AppColors.blue,
      onTertiary: Colors.white,
      error: AppColors.expense,
      onError: Colors.white,
      surface: bg,
      onSurface: text,
      surfaceContainerHighest: card,
      onSurfaceVariant: muted,
      outline: line,
      outlineVariant: line,
    ),
  );

  return base.copyWith(
    textTheme: _textTheme(base.textTheme, text, muted),
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Poppins',
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: text,
      ),
      iconTheme: IconThemeData(color: text, size: 22),
    ),
    cardTheme: CardThemeData(
      color: card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(
            color: isDark
                ? line.withValues(alpha: 0.7)
                : line.withValues(alpha: 0.55)),
      ),
    ),
    dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        elevation: 0,
        textStyle: const TextStyle(
          fontFamily: 'Poppins',
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.pill)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: text,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        side: BorderSide(color: line, width: 1.2),
        textStyle: const TextStyle(
          fontFamily: 'Poppins',
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.pill)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: primary,
        textStyle: const TextStyle(
          fontFamily: 'Poppins',
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: isDark ? AppColors.cardDark2 : Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      hintStyle: TextStyle(fontFamily: 'Poppins', fontSize: 13.5, color: muted),
      labelStyle: TextStyle(fontFamily: 'Poppins', fontSize: 13, color: muted),
      floatingLabelStyle: TextStyle(
        fontFamily: 'Poppins',
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        color: primary,
      ),
      prefixIconColor: muted,
      suffixIconColor: muted,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: BorderSide(color: line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: BorderSide(color: line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: BorderSide(color: primary, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: const BorderSide(color: AppColors.expense),
      ),
      helperStyle:
          TextStyle(fontFamily: 'Poppins', fontSize: 11.5, color: muted),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: isDark ? AppColors.cardDark2 : AppColors.green900,
      contentTextStyle: const TextStyle(
        fontFamily: 'Poppins',
        fontSize: 13,
        color: Colors.white,
      ),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md)),
      insetPadding: const EdgeInsets.all(16),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl)),
      titleTextStyle: TextStyle(
        fontFamily: 'Poppins',
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: text,
      ),
      contentTextStyle: TextStyle(
        fontFamily: 'Poppins',
        fontSize: 13.5,
        height: 1.5,
        color: muted,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      indicatorColor: isDark
          ? AppColors.amber.withValues(alpha: 0.18)
          : AppColors.green900.withValues(alpha: 0.10),
      height: 68,
      elevation: 0,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: 'Poppins',
          fontSize: 10.5,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? primary : muted,
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(size: 22, color: selected ? primary : muted);
      }),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: isDark ? AppColors.cardDark2 : Colors.white,
      side: BorderSide(color: line),
      labelStyle: TextStyle(fontFamily: 'Poppins', fontSize: 12, color: text),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill)),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: muted,
      textColor: text,
      contentPadding: EdgeInsets.zero,
      minVerticalPadding: 8,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: primary,
      linearTrackColor: line,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? onPrimary : muted),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? primary : line),
    ),
    dividerColor: line,
    // InkRipple lebih murah daripada InkSparkle pada GPU lemah/emulator.
    splashFactory: InkRipple.splashFactory,
  );
}

TextTheme _textTheme(TextTheme base, Color text, Color muted) {
  TextStyle t(double size, FontWeight w, {double? h, Color? c, double? ls}) =>
      TextStyle(
        fontFamily: 'Poppins',
        fontSize: size,
        fontWeight: w,
        height: h,
        letterSpacing: ls,
        color: c ?? text,
      );
  return base.copyWith(
    displaySmall: t(30, FontWeight.w700, h: 1.15, ls: -0.6),
    headlineMedium: t(24, FontWeight.w700, h: 1.2, ls: -0.4),
    headlineSmall: t(21, FontWeight.w600, h: 1.25, ls: -0.3),
    titleLarge: t(18, FontWeight.w600, h: 1.3, ls: -0.2),
    titleMedium: t(15.5, FontWeight.w600, h: 1.3),
    titleSmall: t(13.5, FontWeight.w600, h: 1.3),
    bodyLarge: t(14.5, FontWeight.w400, h: 1.5),
    bodyMedium: t(13.5, FontWeight.w400, h: 1.5),
    bodySmall: t(12, FontWeight.w400, h: 1.45, c: muted),
    labelLarge: t(13, FontWeight.w600),
    labelMedium: t(11.5, FontWeight.w500, c: muted),
    labelSmall: t(10.5, FontWeight.w500, c: muted, ls: 0.3),
  );
}

ThemeData lightTheme() => _build(
      brightness: Brightness.light,
      bg: AppColors.bgLight,
      card: AppColors.cardLight,
      line: AppColors.lineLight,
      text: AppColors.textLight,
      muted: AppColors.textMutedLight,
      primary: AppColors.green900,
      onPrimary: Colors.white,
      secondary: AppColors.green700,
    );

ThemeData darkTheme() => _build(
      brightness: Brightness.dark,
      bg: AppColors.bgDark,
      card: AppColors.cardDark,
      line: AppColors.lineDark,
      text: AppColors.textDark,
      muted: AppColors.textMutedDark,
      primary: AppColors.amber,
      onPrimary: const Color(0xFF241703),
      secondary: AppColors.green700,
    );

// ------------------------------------------------------------------ helper ---

/// Alias kompatibilitas untuk layar lama (akan dipensiunkan bertahap).
const colorIncome = AppColors.income;
const colorExpense = AppColors.expense;
const colorWarn = AppColors.warn;
const colorInfo = AppColors.info;
const colorAmber = AppColors.amber;

/// Warna "tone" semantik (badge/callout).
Color toneColor(BuildContext context, String tone) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  switch (tone) {
    case 'success':
    case 'income':
      return isDark ? const Color(0xFF4CC79B) : AppColors.income;
    case 'danger':
    case 'expense':
      return isDark ? const Color(0xFFF0836F) : AppColors.expense;
    case 'warn':
      return isDark ? AppColors.gold : AppColors.warn;
    case 'info':
      return isDark ? const Color(0xFF6BA6CC) : AppColors.info;
    case 'primary':
      return Theme.of(context).colorScheme.primary;
    default:
      return Theme.of(context).colorScheme.onSurfaceVariant;
  }
}

/// Latar lembut untuk tone (chip/badge).
Color toneSoft(BuildContext context, String tone) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final c = toneColor(context, tone);
  return c.withValues(alpha: isDark ? 0.18 : 0.12);
}

bool isDarkMode(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

/// Shadow lembut khas kartu Fintrack.
///
/// Sengaja tipis: shadow ber-blur besar adalah salah satu biaya raster
/// termahal di daftar panjang, jadi dipakai blur kecil dengan alpha rendah.
List<BoxShadow> softShadow(BuildContext context, {double y = 8}) {
  final dark = isDarkMode(context);
  return [
    BoxShadow(
      color: dark
          ? Colors.black.withValues(alpha: 0.28)
          : const Color(0xFF154734).withValues(alpha: 0.06),
      blurRadius: y * 1.3,
      offset: Offset(0, y * 0.35),
    ),
  ];
}
