import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:akunkeuangan_mobile/theme.dart';
import 'package:akunkeuangan_mobile/widgets/chat_theme.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
}

void main() {
  test(
      'chat text, boundaries and focused controls meet measured contrast in both themes',
      () {
    for (final theme in [chatTheme(lightTheme()), chatTheme(darkTheme())]) {
      final cs = theme.colorScheme;
      for (final surface in [cs.surface, cs.surfaceContainerHighest]) {
        expect(contrast(cs.onSurface, surface), greaterThanOrEqualTo(4.5));
        expect(
            contrast(cs.onSurfaceVariant, surface), greaterThanOrEqualTo(4.5));
      }
      expect(contrast(cs.onPrimary, cs.primary), greaterThanOrEqualTo(4.5));
      expect(contrast(cs.onPrimaryContainer, cs.primaryContainer),
          greaterThanOrEqualTo(4.5));
      final side = theme.outlinedButtonTheme.style!.side!.resolve({})!;
      expect(contrast(side.color, cs.surface), greaterThanOrEqualTo(3));
      final focus = theme.iconButtonTheme.style!;
      final focused = {WidgetState.focused};
      expect(
          contrast(focus.foregroundColor!.resolve(focused)!,
              focus.backgroundColor!.resolve(focused)!),
          greaterThanOrEqualTo(4.5));
      expect(contrast(focus.side!.resolve(focused)!.color, cs.surface),
          greaterThanOrEqualTo(3));
      debugPrint(
          'Chat contrast: text ${contrast(cs.onSurface, cs.surface).toStringAsFixed(2)}, muted ${contrast(cs.onSurfaceVariant, cs.surfaceContainerHighest).toStringAsFixed(2)}, button ${contrast(cs.onPrimary, cs.primary).toStringAsFixed(2)}');
    }
  });
}
