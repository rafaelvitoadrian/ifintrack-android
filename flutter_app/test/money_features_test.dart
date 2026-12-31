import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:akunkeuangan_mobile/screens/budget_screen.dart';
import 'package:akunkeuangan_mobile/screens/dashboard_screen.dart';
import 'package:akunkeuangan_mobile/screens/report_view.dart';
import 'package:akunkeuangan_mobile/screens/transaksi_screen.dart';
import 'package:akunkeuangan_mobile/service/access_store.dart';
import 'package:akunkeuangan_mobile/service/ai_chat_service.dart';
import 'package:akunkeuangan_mobile/service/http_client.dart';
import 'package:akunkeuangan_mobile/store/app_store.dart';
import 'package:akunkeuangan_mobile/theme.dart';
import 'package:akunkeuangan_mobile/util/budget.dart';
import 'package:akunkeuangan_mobile/util/format.dart';
import 'package:akunkeuangan_mobile/util/overview_model.dart';
import 'package:akunkeuangan_mobile/util/report_model.dart';
import 'package:akunkeuangan_mobile/widgets/quick_entry_sheet.dart';
import 'package:akunkeuangan_mobile/widgets/trend_charts.dart';
import 'agent_fixtures.dart' show allowAgent, mockStorage;

String _iso(DateTime date) => dateOnly(date.toIso8601String());

const _transferOut = {
  'id': 90,
  'name': 'Transfer ke Tabungan',
  'jenis': 2,
  'nominal': 750000,
  'transactionDate': '2026-12-30T09:00:00',
  'category': null,
  'transfer': {
    'id': 't-1',
    'account': {'id': 2, 'name': 'Tabungan'}
  }
};

/// Server tiruan dengan kontrak transfer, anggaran, ringkasan, dan tren.
class _Server {
  final writes = <http.Request>[];
  final requests = <Uri>[];

  /// Balasan berikutnya untuk sebuah tulisan, sebelum yang normal.
  final failures = <int>[];
  final budgets = <Map<String, dynamic>>[];

  static const accounts = [
    {'id': 1, 'name': 'Harian', 'accountNumber': 'AKN1', 'saldo': 2450000},
    {'id': 2, 'name': 'Tabungan', 'accountNumber': 'AKN2', 'saldo': 15000000},
    {'id': 3, 'name': 'Dana darurat', 'accountNumber': 'AKN3', 'saldo': 8000000},
  ];
  static const categories = [
    {'id': 11, 'category_name': 'Makan & minum', 'category_type': 2},
    {'id': 12, 'category_name': 'Transportasi', 'category_type': 2},
    {'id': 13, 'category_name': 'Belanja rumah', 'category_type': 2},
    {'id': 14, 'category_name': 'Gaji', 'category_type': 1},
  ];

  static http.Response _reply(Object? body, [int status = 200]) => http.Response(
      jsonEncode(body), status,
      headers: {'content-type': 'application/json'});

  Map<String, dynamic> _overview(DateTime date) {
    Map<String, dynamic> spent(int id, String name, num amount) => {
          'category_id': id,
          'category_name': name,
          'category_type': 2,
          'amount': amount
        };
    return {
      'date': _iso(date),
      'daily': [
        for (var back = 0; back < 4; back++)
          for (var day = 1; day <= 28; day++)
            if (back > 0 || day <= date.day)
              {
                'date': _iso(DateTime(date.year, date.month - back, day)),
                'income': day == 1 ? 6500000 : 0,
                'expense': 60000 + day % 5 * 35000 + (back == 0 ? 20000 : 0)
              }
      ],
      'week': {
        'categories': [
          spent(11, 'Makan & minum', 310000),
          spent(12, 'Transportasi', 120000)
        ]
      },
      'month': {
        'categories': [
          spent(12, 'Transportasi', 640000),
          spent(11, 'Makan & minum', 1480000),
          spent(13, 'Belanja rumah', 930000)
        ]
      }
    };
  }

  Map<String, dynamic> _report(Map<String, String> query) {
    final from = DateTime.parse(query['date_from']!);
    final to = DateTime.parse(query['date_to']!);
    final filtered =
        query.containsKey('category_id') || query.containsKey('jenis');
    final buckets = [
      for (var month = DateTime(from.year, from.month), i = 0;
          !month.isAfter(to);
          month = DateTime(month.year, month.month + 1), i++)
        {
          'date': _iso(month),
          'income': 6500000,
          'expense': 4100000 + i % 3 * 900000,
          'balance': filtered ? null : 1000000 + i * 400000
        }
    ];
    return {
      'days': 31,
      'count': 40,
      'income': 6500000,
      'expense': 4100000,
      'opening_balance': filtered ? null : 800000,
      'closing_balance': filtered ? null : 2450000,
      'transfer_net': filtered ? null : -750000,
      'previous_three_month_average': {'income': 6500000, 'expense': 3900000},
      'categories': [
        {
          'category_id': 11,
          'category_name': 'Makan & minum',
          'category_type': 2,
          'amount': 4100000,
          'previous_three_month_average': 3900000
        }
      ],
      'interval': 'month',
      'buckets': buckets,
      'mismatched': 0,
      'undated': 0,
      'invalid': 0
    };
  }

  Future<http.Response> handle(http.Request request) async {
    final uri = request.url;
    final path = uri.path;
    requests.add(uri);
    if (request.method != 'GET') {
      writes.add(request);
      if (failures.isNotEmpty) {
        return _reply({'message': 'Ditolak server'}, failures.removeAt(0));
      }
      return _reply({'id': 1}, 201);
    }
    if (path.endsWith('/overview')) {
      return _reply(
          {'data': _overview(DateTime.parse(uri.queryParameters['date_to']!))});
    }
    if (path.endsWith('/budget')) return _reply({'data': budgets});
    if (path.endsWith('/report')) {
      return _reply({'data': _report(uri.queryParameters)});
    }
    if (path.contains('transaksikeuangan')) {
      if (uri.queryParameters['idTk'] == '90') return _reply(_transferOut);
      final now = DateTime.now();
      final rows = [
        _transferOut,
        {
          'id': 91,
          'name': 'Makan siang',
          'jenis': 2,
          'nominal': 42000,
          'transactionDate': toApiDateTime(now),
          'category': categories.first
        },
        {
          'id': 92,
          'name': 'Gaji Desember',
          'jenis': 1,
          'nominal': 6500000,
          'transactionDate':
              toApiDateTime(now.subtract(const Duration(days: 1))),
          'category': categories.last
        }
      ];
      return _reply({
        'data': rows,
        'pagination': {'page': 1, 'limit': 25, 'total': rows.length},
        'summary': {'income': 6500000, 'expense': 42000}
      });
    }
    if (path.contains('category')) return _reply({'data': categories});
    final id = int.tryParse(uri.pathSegments.last);
    if (id != null) {
      return _reply(accounts.where((row) => row['id'] == id).firstOrNull);
    }
    return _reply({
      'data': accounts,
      'pagination': {'page': 1, 'limit': 25, 'total': accounts.length},
      'summary': {'saldo': 25450000}
    });
  }
}

Map<String, dynamic> _budget(int id, String? name, num amount, num spent,
    {String period = 'month', int daysLeft = 9, num? projected}) {
  final now = DateTime.now();
  final from = DateTime(now.year, now.month);
  return {
    'id': id,
    'category_id': name == null ? null : 10 + id,
    'category_name': name,
    'period': period,
    'date_from': _iso(from),
    'date_to': _iso(DateTime(now.year, now.month + 1, 0)),
    'days_left': daysLeft,
    'amount': amount,
    'spent': spent,
    'remaining': amount - spent,
    'projected': projected ?? spent,
    'recommended_daily': (amount - spent) / daysLeft
  };
}

Future<void> _capture(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('CAPTURE_PREVIEW')) return;
  final boundary = tester
      .renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/qa/money-$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> _settle(WidgetTester tester) => tester.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 5));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Server server;
  late http.Client original;
  setUpAll(() async {
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  setUp(() {
    original = httpClient;
    requestPermissionCheck = AccessStore.instance.allowsRequest;
    mockStorage();
  });
  tearDown(() {
    httpClient = original;
    requestPermissionCheck = null;
  });

  Future<void> start(WidgetTester tester, {bool writes = true}) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(() async {
      await allowAgent(writes: writes);
      server = _Server();
      httpClient = MockClient(server.handle);
      AppStore.instance.invalidate();
      await AppStore.instance.load();
      AppStore.instance.setActiveAccount(1);
    });
    server.requests.clear();
  }

  Future<void> show(WidgetTester tester, Widget screen,
      {bool dark = false, double scale = 1, Size? size}) async {
    if (size != null) await tester.binding.setSurfaceSize(size);
    await tester.pumpWidget(RepaintBoundary(
        key: const ValueKey('shot'),
        child: MaterialApp(
            key: UniqueKey(),
            debugShowCheckedModeBanner: false,
            theme: dark ? darkTheme() : lightTheme(),
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
            home: Scaffold(body: SafeArea(child: screen)))));
    await _settle(tester);
    expect(tester.takeException(), isNull);
  }

  group('models', () {
    test('month trend compares the same day of the three months before', () {
      final model = OverviewModel(DateTime(2026, 3, 31), {
        '2026-03-01': (income: 0, expense: 90),
        '2026-02-28': (income: 0, expense: 30),
        '2026-01-31': (income: 0, expense: 60),
        '2025-12-01': (income: 300, expense: 0),
      }, const [], const []);
      expect(model.trend[2]!, hasLength(31));
      expect(model.total(2), 90);
      expect(model.average(2), 30);
      expect(model.average(1), 100);
      expect(model.trend[2]![27].average, 10);
      // Februari berakhir tanggal 28: pembandingnya berhenti di sana.
      expect(model.month.previousTo, DateTime(2026, 2, 28));
      expect(model.month.change, 200);
      expect(model.week.change, isNull);
    });

    test('the device fallback leaves transfers out', () {
      final model = OverviewModel.local(
          ReportDataset(const [
            _transferOut,
            {
              'id': 1,
              'jenis': 2,
              'nominal': 50,
              'transactionDate': '2026-12-30T10:00:00'
            }
          ], const []),
          DateTime(2026, 12, 31));
      expect(model.total(2), 50);
      expect(model.month.categories.single.name, 'Tanpa kategori');
    });

    test('balances come from the server, or are counted back without it', () {
      Map<String, dynamic> data(List<num?> balances) => {
            'days': 2,
            'count': 2,
            'income': 100,
            'expense': 30,
            'opening_balance': 0,
            'closing_balance': 170,
            'transfer_net': 100,
            'previous_three_month_average': {'income': 0, 'expense': 0},
            'categories': [],
            'interval': 'day',
            'buckets': [
              {
                'date': '2026-12-01',
                'income': 100,
                'expense': 0,
                'balance': balances[0]
              },
              {
                'date': '2026-12-02',
                'income': 0,
                'expense': 30,
                'balance': balances[1]
              }
            ],
            'mismatched': 0,
            'undated': 0,
            'invalid': 0
          };
      // Transfer 100 masuk pada hari kedua.
      final summary = ReportSummary.fromJson(data([100, 170]));
      expect(summary.balances, [100, 170]);
      expect(summary.transfers, 100);
      expect(ReportSummary.fromJson(data([null, null])).balances, [200, 170]);
    });

    test('budget status says what is left in words', () {
      Budget of(num amount, num spent, {num? projected, int daysLeft = 9}) =>
          Budget.fromJson(_budget(1, 'Makan', amount, spent,
              projected: projected, daysLeft: daysLeft));
      expect(of(100, 120).status.text, 'Lewat Rp20 dari batas.');
      expect(of(100, 100).status.tone, 'warn');
      expect(of(1000, 400, projected: 1300).status.text,
          contains('sekitar Rp1.300'));
      expect(of(1000, 100).status,
          (tone: 'income', text: 'Sisa Rp900, sekitar Rp100 per hari sampai akhir bulan.'));
      expect(of(1000, 850).status.tone, 'warn');
      expect(of(1000, 100, daysLeft: 1).status.text, 'Sisa Rp900 untuk hari ini.');
    });
  });

  testWidgets('home shows the month against its average and top spending',
      (tester) async {
    await start(tester);
    server.budgets.addAll([
      _budget(3, 'Belanja rumah', 3000000, 930000),
      _budget(1, 'Makan & minum', 1500000, 1480000),
      _budget(2, 'Transportasi', 600000, 640000),
      _budget(4, null, 9000000, 100000),
    ]);
    const tall = Size(412, 2000);
    await show(tester, const DashboardScreen(), size: tall);
    expect(find.text('Total saldo 3 kantong'), findsOneWidget);
    expect(find.text('Dengan AI'), findsOneWidget);
    expect(find.text('Transfer'), findsOneWidget);
    expect(find.byType(MonthTrend), findsOneWidget);
    expect(find.textContaining('rata-rata 3 bulan sampai tanggal'),
        findsOneWidget);
    // Terbesar dulu, dan anggaran yang paling terpakai dulu.
    expect(
        tester.getTopLeft(find.text('Makan & minum').first).dy,
        lessThan(tester.getTopLeft(find.text('Belanja rumah').first).dy));
    expect(find.text('Lewat Rp40.000 dari batas.'), findsOneWidget);
    expect(find.text('107%'), findsOneWidget);
    expect(find.text('Semua pengeluaran'), findsNothing);
    await _capture(tester, 'home-light');
    await tester.tapAt(tester.getCenter(find.byType(MonthTrend)));
    await _settle(tester);
    expect(find.textContaining('Sampai '), findsOneWidget);
    await tester.tap(find.text('Minggu ini'));
    await _settle(tester);
    expect(find.text('Rp310.000'), findsOneWidget);
    await tester.tap(find.text('Pemasukan').first);
    await _settle(tester);
    await _capture(tester, 'home-income');
    await tester.tap(find.text('Rp310.000'));
    await _settle(tester);
    expect(find.byType(ReportDetailScreen), findsOneWidget);
    await show(tester, const DashboardScreen(), dark: true, size: tall);
    await _capture(tester, 'home-dark');
    await show(tester, const DashboardScreen(),
        scale: 1.6, size: const Size(320, 3000));
    await _capture(tester, 'home-small');
  });

  testWidgets('a viewer sees no way to record from home', (tester) async {
    await start(tester, writes: false);
    await show(tester, const DashboardScreen());
    for (final label in ['Catat kas', 'Dengan AI', 'Transfer']) {
      expect(find.text(label), findsNothing);
    }
  });

  testWidgets('a retried transfer keeps its ID and refuses equal pockets',
      (tester) async {
    await start(tester);
    await show(tester, const DashboardScreen());
    await tester.tap(find.text('Transfer'));
    await _settle(tester);
    expect(find.text('Transfer antar kantong'), findsOneWidget);
    await _capture(tester, 'transfer');
    final submit = find.widgetWithText(FilledButton, 'Transfer').last;
    await tester.tap(submit);
    await _settle(tester);
    expect(find.text('Nominal harus lebih dari 0.'), findsOneWidget);
    expect(server.writes, isEmpty);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Nominal transfer'), '750.000');
    await tester.tap(find.byType(DropdownButtonFormField<int>).first);
    await _settle(tester);
    await tester.tap(find.text('Tabungan').last);
    await _settle(tester);
    await tester.tap(submit);
    await _settle(tester);
    expect(find.text('Pilih dua kantong yang berbeda.'), findsOneWidget);
    expect(server.writes, isEmpty);
    await tester.tap(find.byType(DropdownButtonFormField<int>).last);
    await _settle(tester);
    await tester.tap(find.text('Harian').last);
    await _settle(tester);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Biaya transfer (opsional)'),
        '2.500');
    server.failures.addAll([503, 409]);
    await tester.tap(submit);
    await _settle(tester);
    expect(find.text('Dari kantong'), findsOneWidget,
        reason: 'A failure keeps the form open');
    // Percobaan pertama ternyata tersimpan: 409 berarti sudah tercatat.
    await tester.tap(submit);
    await _settle(tester);
    expect(find.text('Dari kantong'), findsNothing);
    expect(find.text('Transfer dicatat di kedua kantong.'), findsOneWidget);
    final sent = [for (final r in server.writes) jsonDecode(r.body) as Map];
    expect(sent, hasLength(2));
    expect(sent[0]['requestId'], sent[1]['requestId']);
    expect(sent[0], containsPair('fromAccount', 2));
    expect(sent[0], containsPair('toAccount', 1));
    expect(sent[0], containsPair('nominal', 750000));
    expect(sent[0], containsPair('fee', 2500));
  });

  testWidgets('transfer rows are neutral and cannot be edited', (tester) async {
    await start(tester);
    await show(tester, const TransaksiScreen());
    expect(find.textContaining('Antar kantong'), findsOneWidget);
    expect(find.byIcon(Icons.swap_horiz_rounded), findsOneWidget);
    await _capture(tester, 'transactions');
    await tester.tap(find.text('Transfer ke Tabungan'));
    await _settle(tester);
    expect(find.text('Ke kantong'), findsOneWidget);
    expect(find.text('Tabungan'), findsOneWidget);
    expect(find.text('Ubah'), findsNothing);
    await _capture(tester, 'transfer-detail');
    await tester.tap(find.text('Hapus'));
    await _settle(tester);
    expect(find.text('Hapus transfer?'), findsOneWidget);
    expect(find.textContaining('kedua kantong'), findsOneWidget);
  });

  testWidgets('budgets are created, explained and deleted', (tester) async {
    await start(tester);
    await show(tester, const BudgetScreen());
    expect(find.text('Belum ada anggaran di kantong ini'), findsOneWidget);
    await _capture(tester, 'budget-empty');
    await tester.tap(find.text('Buat anggaran'));
    await _settle(tester);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Batas pengeluaran'), '1.500.000');
    await tester.tap(find.text('Semua pengeluaran'));
    await _settle(tester);
    expect(find.text('Gaji'), findsNothing);
    await tester.tap(find.text('Makan & minum').last);
    await _settle(tester);
    await _capture(tester, 'budget-form');
    server.failures.add(409);
    final save = find.widgetWithText(FilledButton, 'Simpan');
    await tester.tap(save);
    await _settle(tester);
    expect(find.textContaining('sudah punya anggaran'), findsOneWidget);
    server.budgets.addAll([
      _budget(1, 'Makan & minum', 1500000, 900000, projected: 1700000),
      _budget(2, 'Transportasi', 600000, 640000),
      _budget(3, null, 2000000, 300000, period: 'week', daysLeft: 4),
    ]);
    await tester.tap(save);
    await _settle(tester);
    expect(jsonDecode(server.writes.last.body), {
      'idAkun': 1,
      'category_id': 11,
      'period': 'month',
      'amount': 1500000
    });
    expect(find.text('Bulan ini'), findsOneWidget);
    expect(find.text('Minggu ini'), findsOneWidget);
    await _capture(tester, 'budget');
    await tester.tap(find.text('Transportasi'));
    await _settle(tester);
    await _capture(tester, 'budget-detail');
    await tester.tap(find.text('Hapus'));
    await _settle(tester);
    await tester.tap(find.text('Hapus').last);
    await _settle(tester);
    expect(server.writes.last.method, 'DELETE');
    expect(server.writes.last.url.path, endsWith('/budget/2'));
    await show(tester, const BudgetScreen(),
        dark: true, scale: 1.6, size: const Size(320, 1400));
    await _capture(tester, 'budget-small');
  });

  testWidgets('monthly trends switch measure, range and category',
      (tester) async {
    await start(tester);
    const size = Size(412, 1300);
    await show(tester, const ReportScreen(), size: size);
    expect(find.text('Saldo akhir'), findsOneWidget);
    expect(find.text('Keluar ke kantong lain'), findsOneWidget);
    await _capture(tester, 'report');
    await tester.tap(find.text('Tren per bulan'));
    await _settle(tester);
    expect(find.byType(MonthBars), findsOneWidget);
    expect(find.textContaining('dari bulan sebelumnya'), findsNWidgets(5));
    await _capture(tester, 'trend');
    await tester.tap(find.text('Semua kategori'));
    await _settle(tester);
    expect(find.text('Gaji'), findsNothing);
    await tester.tap(find.text('Transportasi'));
    await _settle(tester);
    expect(server.requests.last.queryParameters['category_id'], '12');
    await tester.tap(find.text('Saldo'));
    await _settle(tester);
    expect(server.requests.last.queryParameters['category_id'], isNull);
    expect(find.textContaining('3.000.000'.replaceAll('.', '.\u200B')),
        findsWidgets);
    await tester.tap(find.text('6 bulan'));
    await _settle(tester);
    await tester.tap(find.text('24 bulan'));
    await _settle(tester);
    await _capture(tester, 'trend-balance');
    await show(tester, const ReportScreen(),
        dark: true, scale: 1.6, size: const Size(320, 1600));
    await tester.tap(find.text('Tren per bulan'));
    await _settle(tester);
    expect(tester.takeException(), isNull);
    await _capture(tester, 'trend-small');
  });

  testWidgets('quick entry is reviewed first and never saves a row twice',
      (tester) async {
    await start(tester);
    final asked = <http.Request>[];
    final backend = server.handle;
    httpClient = MockClient(backend);
    final service = AiChatService(
        clientFactory: () => MockClient((request) async {
              asked.add(request);
              return http.Response(
                  jsonEncode({
                    'items': [
                      {
                        'name': 'Kopi',
                        'amount': 25000,
                        'type': 2,
                        'categoryId': 11,
                        'date': _iso(DateTime.now())
                      },
                      {
                        'name': 'Parkir',
                        'amount': 5000,
                        'type': 2,
                        'categoryId': null,
                        'date': '2026-12-01'
                      },
                      {
                        'name': 'Gaji',
                        'amount': 4500000,
                        'type': 1,
                        'categoryId': 14,
                        'date': '2026-12-01'
                      }
                    ]
                  }),
                  200,
                  headers: {'content-type': 'application/json'});
            }));
    late BuildContext host;
    await show(tester, Builder(builder: (context) {
      host = context;
      return const SizedBox.expand();
    }));
    final result = showQuickEntrySheet(
        host, Map<String, dynamic>.from(_Server.accounts.first),
        service: service);
    await _settle(tester);
    await tester.tap(find.text('Baca catatan'));
    await _settle(tester);
    expect(find.textContaining('Tulis dulu transaksi'), findsOneWidget);
    expect(asked, isEmpty);
    await tester.enterText(
        find.byType(TextField), 'kopi 25 ribu, parkir 5 ribu, gaji 4,5 juta');
    await _settle(tester);
    await _capture(tester, 'quick-write');
    await tester.tap(find.text('Baca catatan'));
    // Aliran respons chat selesai di zona waktu nyata.
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    await _settle(tester);
    expect(find.text('Simpan 3 transaksi'), findsOneWidget);
    expect(asked.single.url.path, endsWith('/quick-entry'));
    expect(jsonDecode(asked.single.body)['accountId'], 1);
    expect(find.textContaining('Belum disimpan'), findsOneWidget);
    expect(server.writes, isEmpty);
    await _capture(tester, 'quick-review');
    await tester.tap(find.byTooltip('Buang Gaji'));
    await _settle(tester);
    await tester.tap(find.text('Parkir'));
    await _settle(tester);
    await _capture(tester, 'quick-edit');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Nominal transaksi'), '6.000');
    await tester.tap(find.text('Pakai'));
    await _settle(tester);
    expect(find.text('Pengeluaran Rp31.000'), findsOneWidget);

    // Baris kedua gagal: yang pertama tidak dikirim lagi.
    httpClient = MockClient((request) async {
      if (request.method == 'POST' && server.writes.length == 1) {
        server.failures.add(503);
      }
      return backend(request);
    });
    await tester.tap(find.text('Simpan 2 transaksi'));
    await _settle(tester);
    expect(find.textContaining('1 transaksi tersimpan, 1 belum.'),
        findsOneWidget);
    expect(find.text('Kopi'), findsNothing);
    httpClient = MockClient(backend);
    await tester.tap(find.text('Simpan 1 transaksi'));
    await _settle(tester);
    expect(await result, isTrue);
    final sent = [for (final r in server.writes) jsonDecode(r.body) as Map];
    expect(sent.map((row) => row['name']), ['Kopi', 'Parkir', 'Parkir']);
    expect(sent.last['nominal'], 6000);
    expect(sent.last['transactionDate'], '2026-12-01T12:00:00');
  });
}
