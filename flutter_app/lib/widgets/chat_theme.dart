import 'package:flutter/material.dart';

ThemeData chatTheme(ThemeData base) {
  final cs = base.colorScheme;
  final focus = ButtonStyle(
    backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused) ? cs.surface : null),
    foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.focused) ? cs.onSurface : null),
    side: WidgetStateProperty.resolveWith((states) =>
        states.contains(WidgetState.focused)
            ? BorderSide(color: cs.onSurface, width: 2)
            : null),
  );
  return base.copyWith(
    iconButtonTheme: IconButtonThemeData(
        style:
            (base.iconButtonTheme.style ?? const ButtonStyle()).merge(focus)),
    filledButtonTheme: FilledButtonThemeData(
        style:
            (base.filledButtonTheme.style ?? const ButtonStyle()).merge(focus)),
    textButtonTheme: TextButtonThemeData(
        style:
            (base.textButtonTheme.style ?? const ButtonStyle()).merge(focus)),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: (base.outlinedButtonTheme.style ?? const ButtonStyle()).copyWith(
      side: WidgetStateProperty.resolveWith((states) => BorderSide(
          color: states.contains(WidgetState.focused)
              ? cs.onSurface
              : cs.onSurfaceVariant,
          width: states.contains(WidgetState.focused) ? 2 : 1)),
    )),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: cs.onSurfaceVariant))),
  );
}
