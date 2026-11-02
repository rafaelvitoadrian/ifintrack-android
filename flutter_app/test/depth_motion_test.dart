import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:akunkeuangan_mobile/widgets/depth_motion.dart';

void main() {
  testWidgets('depth motion settles and preserves taps without idle tickers',
      (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DepthMotion(
      child: TextButton(onPressed: () => taps++, child: const Text('Pilih')),
    ))));
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
    await tester.tap(find.text('Pilih'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'reduced motion never schedules animation and hidden tabs stay idle',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: const DepthMotion(child: SizedBox(width: 100, height: 60)),
    )));
    expect(tester.binding.transientCallbackCount, 0);
    final transform = tester.widget<Transform>(find.byType(Transform).last);
    // No rotation, though the static perspective entry can remain present.
    expect(transform.transform.entry(0, 0), 1);
    expect(transform.transform.entry(1, 1), 1);
    await tester.pumpWidget(const MaterialApp(
        home: TickerMode(
      enabled: false,
      child: DepthMotion(child: SizedBox(width: 100, height: 60)),
    )));
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });
}
