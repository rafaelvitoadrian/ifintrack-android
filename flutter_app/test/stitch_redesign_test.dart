import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:akunkeuangan_mobile/screens/home_screen.dart';
import 'package:akunkeuangan_mobile/screens/transaksi_screen.dart';
import 'package:akunkeuangan_mobile/service/access_store.dart';
import 'package:akunkeuangan_mobile/service/http_client.dart';
import 'package:akunkeuangan_mobile/store/app_store.dart';
import 'package:akunkeuangan_mobile/theme.dart';
import 'package:akunkeuangan_mobile/util/format.dart';
import 'package:akunkeuangan_mobile/widgets/report_charts.dart';
import 'agent_fixtures.dart' show allowAgent, mockStorage;

const _pockets = [
  {
    'ident': 1,
    'name': 'CashFlowDaily',
    'accountNumber': 'AKUNF9ZCIGYP',
    'saldo': 7602344,
    'identActivationType': 1
  },
  {
    'ident': 2,
    'name': 'Tabungan',
    'accountNumber': 'RVA003',
    'saldo': 15000000,
    'identActivationType': 1
  },
  {
    'ident': 3,
    'name': 'WARE_IN_OUT',
    'accountNumber': 'RVA002',
    'saldo': 3420000,
    'identActivationType': 1
  },
];
final _transactions = [
  {
    'ident': 1,
    'name': 'Kopi & roti',
    'nominal': 42000,
    'jenis': 2,
    'transactionDate': DateTime.now().toIso8601String(),
    'category': {'id': 1, 'category_name': 'Jajan & F&B'}
  },
  {
    'ident': 2,
    'name': 'Gaji pokok',
    'nominal': 4250000,
    'jenis': 1,
    'transactionDate':
        DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
    'category': {'id': 2, 'category_name': 'Gaji'}
  },
  {
    'ident': 3,
    'name': 'Belanja rumah',
    'nominal': 385000,
    'jenis': 2,
    'transactionDate':
        DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
    'category': {'id': 3, 'category_name': 'Belanja'}
  },
];
const _categories = [
  {'ident': 1, 'category_name': 'Jajan & F&B', 'category_type': 2},
  {'ident': 2, 'category_name': 'Gaji', 'category_type': 1},
  {'ident': 3, 'category_name': 'Belanja', 'category_type': 2},
];

Future<void> _capture(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('CAPTURE_PREVIEW')) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('stitch-preview')));
  await tester.runAsync(() async {
    final screenshot = await boundary.toImage(pixelRatio: 2);
    final bytes = await screenshot.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/qa/stitch-$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    screenshot.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  setUp(mockStorage);
  testWidgets('a session without allowed resources can still log out',
      (tester) async {
    final original = httpClient;
    addTearDown(() => httpClient = original);
    await tester.runAsync(() => allowAgent(ai: false, writes: false));
    var exited = false;
    await tester.pumpWidget(MaterialApp(
        theme: lightTheme(), home: HomeScreen(onLogout: () => exited = true)));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Belum ada menu yang bisa diakses.'), findsOneWidget);
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Keluar'));
    await tester.pumpAndSettle();
    expect(exited, isTrue);
  });
  testWidgets(
      'chart colors and filled button focus remain readable on both themes',
      (tester) async {
    double contrast(Color foreground, Color background) {
      final a = foreground.computeLuminance(),
          b = background.computeLuminance();
      return a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
    }

    for (final theme in [lightTheme(), darkTheme()]) {
      await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Builder(builder: (context) {
            final actualTheme = Theme.of(context);
            final surface = actualTheme.cardTheme.color!;
            for (var i = 0; i < AppColors.chips.length; i++) {
              expect(
                  contrast(reportCategoryColor(i, context: context), surface),
                  greaterThanOrEqualTo(4.5));
            }
            for (final tone in ['income', 'expense']) {
              expect(contrast(toneColor(context, tone), surface),
                  greaterThanOrEqualTo(4.5));
            }
            final focus = actualTheme.filledButtonTheme.style!.side!
                .resolve({WidgetState.focused})!;
            expect(contrast(focus.color, actualTheme.colorScheme.primary),
                greaterThanOrEqualTo(3));
            return const SizedBox();
          })));
    }
  });
  testWidgets(
      'dashboard quick entry, privacy, tab navigation and form increments work in both themes',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 892);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final originalClient = httpClient;
    addTearDown(() {
      httpClient = originalClient;
    });
    await tester.runAsync(() => allowAgent());
    var writes = 0;
    httpClient = MockClient((request) async {
      if (request.method != 'GET') writes++;
      final path = request.url.path;
      final Object data = path.contains('transaksikeuangan')
          ? _transactions
          : path.contains('category')
              ? _categories
              : _pockets;
      return http.Response(jsonEncode(data), 200,
          headers: {'content-type': 'application/json'});
    });
    for (final dark in [false, true]) {
      await tester.pumpWidget(const SizedBox());
      AppStore.instance.invalidate();
      await AppStore.instance.load();
      AppStore.instance.setActiveAccount(1);
      await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: dark ? darkTheme() : lightTheme(),
          home: RepaintBoundary(
              key: const ValueKey('stitch-preview'),
              child: Column(children: [
                Container(
                    height: 22,
                    color: AppColors.green900,
                    alignment: Alignment.center,
                    child: const Text('PRATINJAU · DATA UJI',
                        style: TextStyle(
                            decoration: TextDecoration.none,
                            fontFamily: AppTypography.family,
                            color: Colors.white,
                            fontSize: 10))),
                Expanded(
                    child: HomeScreen(key: ValueKey(dark), onLogout: () {})),
              ]))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _capture(tester, 'home-${dark ? 'dark' : 'light'}');
      await tester.tap(find.byTooltip('Sembunyikan saldo'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tampilkan saldo'), findsOneWidget);
      await tester.tap(find.descendant(
          of: find.byType(AppBar), matching: find.text('CashFlowDaily')));
      await tester.pumpAndSettle();
      expect(find.text('Pilih kantong'), findsOneWidget);
      expect(find.textContaining(fmtMoney(15000000)), findsNothing);
      await tester.enterText(find.byType(TextField).last, 'Tab');
      tester.view.viewInsets = const FakeViewPadding(bottom: 695);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Tab'), findsOneWidget);
      expect(find.text('Tabungan'), findsOneWidget);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tabungan').last);
      await tester.pumpAndSettle();
      expect(AppStore.instance.activeAccountId, 2);
      expect(find.byTooltip('Tampilkan saldo'), findsOneWidget);
      await tester.tap(find.byType(NavigationDestination).at(2));
      await tester.pumpAndSettle();
      expect(find.text(fmtMoney(26022344, wrap: true)), findsNothing);
      expect(find.text(fmtMoney(7602344, wrap: true)), findsNothing);
      await tester.tap(find.byType(NavigationDestination).first);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(
          of: find.byType(AppBar), matching: find.text('Tabungan')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CashFlowDaily').last);
      await tester.pumpAndSettle();
      expect(AppStore.instance.activeAccountId, 1);
      await tester.tap(find.byTooltip('Tampilkan saldo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Catat kas'));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionEditorSheet), findsOneWidget);
      await tester.tap(find.text('+10rb'));
      await tester.tap(find.text('+50rb'));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<TextField>(find.byType(TextField).first)
              .controller!
              .text,
          '60000');
      await tester.enterText(find.byType(TextField).first, '10,5');
      await tester.tap(find.text('+10rb'));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<TextField>(find.byType(TextField).first)
              .controller!
              .text,
          '10010,5');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(TransactionEditorSheet), findsNothing);
      expect(writes, 0,
          reason:
              'Opening or cancelling the editor must never send a write request.');
      for (final tab in [1, 2, 3, 4, 0]) {
        await tester.tap(find.byType(NavigationDestination).at(tab));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (tab != 0)
          await _capture(tester, 'tab-$tab-${dark ? 'dark' : 'light'}');
        if (tab == 1 || tab == 2) {
          final label = tab == 1 ? 'Cari transaksi' : 'Cari kantong';
          final field = find.widgetWithText(TextField, label);
          await tester.enterText(field, 'Tidak ditemukan');
          await tester.pumpAndSettle();
          expect(find.text('Surplus'), findsNothing);
          expect(find.text('Defisit'), findsNothing);
          await tester.tap(find.byTooltip('Hapus pencarian'));
          await tester.pumpAndSettle();
          expect(tester.widget<TextField>(field).controller!.text, isEmpty);
          if (tab == 1) expect(find.text('Surplus'), findsOneWidget);
        }
        if (tab == 4) {
          await tester.tap(find.text('Kategori'));
          await tester.pumpAndSettle();
          await _capture(tester, 'categories-${dark ? 'dark' : 'light'}');
          await tester.tap(find.text('Tambah'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Tutup'));
          await tester.pumpAndSettle();
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.text('Keluar'), findsOneWidget);
        }
      }
      await tester.tap(find.text('Analisis'));
      await tester.pumpAndSettle();
      expect(find.text('Laporan keuangan'), findsOneWidget);
      await tester.tap(find.byType(NavigationDestination).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kantong').first);
      await tester.pumpAndSettle();
      expect(find.text('Kantong saya'), findsOneWidget);
      expect(AccessStore.instance.can('transaksi', 'initiate'), isTrue);
      expect(writes, 0);
    }
  });
}
