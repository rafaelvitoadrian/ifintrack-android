import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:akunkeuangan_mobile/screens/login_screen.dart';
import 'package:akunkeuangan_mobile/screens/transaksi_screen.dart';
import 'package:akunkeuangan_mobile/theme.dart';
import 'package:akunkeuangan_mobile/util/transaction_filters.dart';
import 'package:akunkeuangan_mobile/widgets/category_selector.dart';
import 'package:akunkeuangan_mobile/widgets/transaction_period_picker.dart';
import 'package:akunkeuangan_mobile/widgets/account_picker.dart';
import 'package:akunkeuangan_mobile/store/app_store.dart';

const categories = <Map<String, dynamic>>[
  {'id': 1, 'category_name': 'Gaji', 'category_type': 1},
  {'id': 2, 'category_name': 'Bonus', 'category_type': '1'},
  {'id': 3, 'category_name': 'Makan siang', 'category_type': 2},
  {'id': 4, 'category_name': 'Transportasi', 'category_type': 2},
];

Future<void> capture(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('CAPTURE_PREVIEW')) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('preview')));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/qa/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('Poppins')
          ..addFont(rootBundle.load('assets/fonts/Poppins-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Poppins-SemiBold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });

  test('calendar filters include final day, leap day and weeks crossing years',
      () {
    final leap = periodBounds(TransactionPeriod.month, DateTime(2024, 2, 29));
    expect(leap.start, DateTime(2024, 2));
    expect(leap.end, DateTime(2024, 3));
    expect(
        matchesPeriod({'transactionDate': '2024-02-29T23:59:59'},
            TransactionPeriod.month, DateTime(2024, 2)),
        isTrue);
    expect(
        matchesPeriod({'transactionDate': '2024-03-01T00:00:00'},
            TransactionPeriod.month, DateTime(2024, 2)),
        isFalse);
    final week = periodBounds(TransactionPeriod.week, DateTime(2026, 1, 1));
    expect(week.start, DateTime(2025, 12, 29));
    expect(week.end, DateTime(2026, 1, 5));
    expect(
        matchesPeriod({'transactionDate': '2026-01-02T23:59:59'},
            TransactionPeriod.range, DateTime(2026, 1, 1),
            rangeEnd: DateTime(2026, 1, 2)),
        isTrue);
    expect(
        matchesPeriod({'transactionDate': 'invalid'}, TransactionPeriod.day,
            DateTime(2026)),
        isFalse);
    expect(
        matchesPeriod({'transactionDate': 'invalid'}, TransactionPeriod.all,
            DateTime(2026)),
        isTrue);
    expect(
        matchesPeriod({'transactionDate': '2027-01-01'}, TransactionPeriod.year,
            DateTime(2026)),
        isFalse);
  });
  test('newest and oldest ordering keep missing dates last', () {
    final rows = <Map<String, dynamic>>[
      {'id': 1, 'transactionDate': '2026-10-01T12:00:00'},
      {'id': 2, 'transactionDate': null},
      {'id': 3, 'transactionDate': '2026-10-20T10:00:00'},
    ];
    rows.sort(compareTransactionDates);
    expect(rows.map((r) => r['id']), [3, 1, 2]);
    rows.sort((a, b) => compareTransactionDates(a, b, newestFirst: false));
    expect(rows.map((r) => r['id']), [1, 3, 2]);
  });
  test('category direction cannot cross from income to expense', () {
    expect(categoriesForDirection(categories, 1).map((c) => c['id']), [1, 2]);
    expect(categoryMatchesDirection(categories, 1, 2), isFalse);
    expect(categoryMatchesDirection(categories, 3, 2), isTrue);
    expect(categoryMatchesDirection(categories, null, 2), isTrue);
  });

  testWidgets('login fills screen with no footer IP; picker has no manual ID',
      (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    for (final size in [
      const Size(320, 568),
      const Size(360, 800),
      const Size(800, 360)
    ]) {
      tester.view.physicalSize = size;
      for (final scale in [1.0, 1.8]) {
        for (final dark in [false, true]) {
          await tester.pumpWidget(MaterialApp(
              theme: dark ? darkTheme() : lightTheme(),
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!),
              home: RepaintBoundary(
                  key: const ValueKey('preview'),
                  child: LoginScreen(key: ValueKey('$size$scale$dark')))));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(tester.getSize(find.byKey(const ValueKey('login-background'))),
              size);
          expect(
              find.text('IFINTRACK · personal finance tracker'), findsNothing);
          expect(find.text('http://192.168.100.210:9090'), findsNothing);
          if (size.width == 360 && scale == 1)
            await capture(tester, 'login-${dark ? 'dark' : 'light'}');
          await tester.fling(
              find.byType(Scrollable).first, const Offset(0, -900), 1000);
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Pengaturan koneksi'));
          await tester.tap(find.text('Pengaturan koneksi'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          // Keyboard can appear without shrinking the background to a small hero.
          await tester.pumpWidget(const SizedBox());
        }
      }
    }
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: AccountGateView(
                gate: const GateState(status: GateStatus.noAccounts),
                onResolved: () async {}))));
    expect(find.text('Masukkan ID kantong'), findsNothing);
  });

  testWidgets(
      'create and edit category selection searches and clears on direction switch',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final edit in [false, true]) {
      await tester.pumpWidget(MaterialApp(
          theme: lightTheme(),
          home: Scaffold(
              body: RepaintBoundary(
                  key: const ValueKey('preview'),
                  child: TransactionEditorSheet(
                      key: ValueKey(edit),
                      kategori: categories,
                      defaultJenis: 1,
                      akunId: 1,
                      row: edit
                          ? {
                              'id': 5,
                              'name': 'Gaji bulanan',
                              'jenis': 1,
                              'nominal': 5000000,
                              'category': {'id': 1},
                              'transactionDate': '2026-10-23T10:00:00'
                            }
                          : null,
                      onSaved: () async {})))));
      await tester.pumpAndSettle();
      expect(find.text('Gaji'), findsOneWidget);
      expect(find.text('Makan siang'), findsNothing);
      if (!edit) {
        await tester.tap(find.ancestor(
            of: find.text('Gaji'), matching: find.byType(ChoiceChip)));
        await tester.pumpAndSettle();
      }
      final search = find.descendant(
          of: find.byType(CategorySelector), matching: find.byType(TextField));
      await tester.enterText(search, 'bonus');
      await tester.pumpAndSettle();
      expect(find.text('Bonus'), findsOneWidget);
      expect(find.text('Gaji'), findsNothing);
      await tester.tap(find.ancestor(
          of: find.text('Bonus'), matching: find.byType(ChoiceChip)));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<CategorySelector>(find.byType(CategorySelector))
              .selectedId,
          2);
      await tester.tap(find.text('Pengeluaran'));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<CategorySelector>(find.byType(CategorySelector))
              .selectedId,
          isNull);
      expect(find.text('Makan siang'), findsOneWidget);
      expect(find.text('Bonus'), findsNothing);
      await tester.tap(find.ancestor(
          of: find.text('Makan siang'), matching: find.byType(ChoiceChip)));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<CategorySelector>(find.byType(CategorySelector))
              .selectedId,
          3);
      expect(tester.takeException(), isNull);
      await capture(tester, edit ? 'transaction-edit' : 'transaction-create');
    }
  });

  testWidgets('period controls navigate month end, sort and choose a year',
      (tester) async {
    var period = TransactionPeriod.month;
    var anchor = DateTime(2024, 1, 31);
    DateTime? end;
    var newest = true;
    await tester.pumpWidget(MaterialApp(
        theme: lightTheme(),
        home: Scaffold(
            body: StatefulBuilder(
                builder: (context, setState) => TransactionPeriodPicker(
                    period: period,
                    anchor: anchor,
                    rangeEnd: end,
                    newestFirst: newest,
                    onChanged: (p, a, e) => setState(() {
                          period = p;
                          anchor = a;
                          end = e;
                        }),
                    onSort: (v) => setState(() => newest = v))))));
    await tester.tap(find.byTooltip('Periode berikutnya'));
    await tester.pumpAndSettle();
    expect(anchor, DateTime(2024, 2));
    await tester.tap(find.text('Terbaru dahulu'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckedPopupMenuItem<bool>).last);
    await tester.pumpAndSettle();
    expect(newest, isFalse);
    await tester.tap(find.text('Tahunan'));
    await tester.pumpAndSettle();
    expect(period, TransactionPeriod.year);
    await tester.tap(find.text('2024'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih tahun'), findsOneWidget);
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('editor wraps long category names at 320px and enlarged text',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final dark in [false, true]) {
      await tester.pumpWidget(MaterialApp(
          theme: dark ? darkTheme() : lightTheme(),
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.8)),
              child: child!),
          home: Scaffold(
              body: TransactionEditorSheet(
                  key: ValueKey(dark),
                  kategori: [
                    ...categories,
                    {
                      'id': 7,
                      'category_name':
                          'Pendapatan tambahan keluarga untuk tabungan pendidikan',
                      'category_type': 1
                    }
                  ],
                  defaultJenis: 1,
                  onSaved: () async {}))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (var i = 0; i < 7; i++) {
        await tester.drag(
            find.byType(SingleChildScrollView), const Offset(0, -200));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    }
  });
}
