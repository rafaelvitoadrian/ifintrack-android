import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:akunkeuangan_mobile/screens/report_view.dart';
import 'package:akunkeuangan_mobile/theme.dart';
import 'package:akunkeuangan_mobile/service/report_source.dart';
import 'package:akunkeuangan_mobile/util/report_model.dart';
import 'package:akunkeuangan_mobile/widgets/brand.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('category drilldown keeps icons centered and money readable',
      (tester) async {
    await tester.runAsync(() async {
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
      await (FontLoader('Poppins')
            ..addFont(rootBundle.load('assets/fonts/Poppins-Regular.ttf'))
            ..addFont(rootBundle.load('assets/fonts/Poppins-SemiBold.ttf')))
          .load();
    });
    final data = ReportDataset([
      for (var i = 0; i < 3; i++)
        {
          'id': i,
          'name': 'Gaji bulan ${i == 0 ? 'desember' : 'november'} 2025',
          'description': 'Salary',
          'nominal': i == 0 ? 9090000 : 1234567890,
          'transactionDate':
              i == 0 ? '2025-12-23T09:00:00' : '2025-11-24T10:00:00',
          'jenis': 1,
          'category': {'id': 1}
        },
      {
        'id': 4,
        'name': 'Internet',
        'nominal': 5500000,
        'transactionDate': '2025-12-01T12:00:00',
        'jenis': 1,
        'category': {'id': 2}
      },
    ], [
      {'id': 1, 'category_name': 'Salary', 'category_type': 1},
      {
        'id': 2,
        'category_name': 'Uang internet dari kantor',
        'category_type': 1
      },
    ]);
    final capture = GlobalKey();
    Future<void> show(Size size, bool dark, double scale) async {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(RepaintBoundary(
          key: capture,
          child: MaterialApp(
            key: UniqueKey(),
            debugShowCheckedModeBanner: false,
            theme: dark ? darkTheme() : lightTheme(),
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
            home: ReportDetailScreen(
                key: UniqueKey(),
                source: LocalReportSource(data),
                initialRange: ReportRange(ReportPeriod.year, DateTime(2025)),
                direction: 1,
                accountName: 'CashFlowNew'),
          )));
      await tester.pumpAndSettle();
    }

    Future<void> screenshot(String name) async {
      if (!const bool.fromEnvironment('CAPTURE_PREVIEW')) return;
      await tester.runAsync(() async {
        final boundary =
            capture.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final img = await boundary.toImage(pixelRatio: 2);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        final file = File('build/qa/$name.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
        img.dispose();
      });
    }

    for (final size in [
      const Size(320, 568),
      const Size(367, 830),
      const Size(800, 360)
    ]) {
      for (final dark in [false, true]) {
        for (final scale in [1.0, 1.8]) {
          await show(size, dark, scale);
          final scroll = find.byType(Scrollable).first;
          await tester.scrollUntilVisible(find.text('Salary'), 200,
              scrollable: scroll);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final icon = find.descendant(
              of: find.byType(MenuIcon).first, matching: find.byType(Icon));
          expect(tester.getCenter(icon),
              tester.getCenter(find.byType(MenuIcon).first));
          expect(tester.getSize(find.byType(MenuIcon).first),
              const Size.square(44));
          if (size.width == 367 && scale == 1) {
            await tester.drag(scroll, const Offset(0, -120));
            await tester.pumpAndSettle();
            await screenshot(
                'report-category-fixed-${dark ? 'dark' : 'light'}');
          }
          await tester.ensureVisible(find.text('Salary'));
          await tester.tap(find.text('Salary'));
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(find.text('23 Des 2025'), 180,
              scrollable: find.byType(Scrollable).last);
          await tester.pumpAndSettle();
          expect(find.text('23 Des 2025'), findsOneWidget);
          await tester.scrollUntilVisible(find.text('Rp9.090.000'), 100,
              scrollable: find.byType(Scrollable).last);
          await tester.pumpAndSettle();
          final amount = tester.widget<Text>(find.text('Rp9.090.000'));
          expect(amount.style?.fontSize, greaterThanOrEqualTo(18));
          expect(tester.takeException(), isNull);
          if (size.width == 367 && scale == 1) {
            await tester.drag(
                find.byType(Scrollable).last, const Offset(0, -160));
            await tester.pumpAndSettle();
            await screenshot(
                'report-transactions-fixed-${dark ? 'dark' : 'light'}');
          }
          await tester.scrollUntilVisible(
              find.text('Gaji bulan november 2025').first, 160,
              scrollable: find.byType(Scrollable).last);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      }
    }
    await tester.pumpWidget(const SizedBox());
    await tester.binding.setSurfaceSize(null);
  });
}
