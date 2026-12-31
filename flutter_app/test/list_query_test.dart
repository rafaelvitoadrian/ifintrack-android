import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:akunkeuangan_mobile/screens/account_screen.dart';
import 'package:akunkeuangan_mobile/screens/dashboard_screen.dart';
import 'package:akunkeuangan_mobile/screens/kategori_screen.dart';
import 'package:akunkeuangan_mobile/screens/transaksi_screen.dart';
import 'package:akunkeuangan_mobile/screens/users_screen.dart';
import 'package:akunkeuangan_mobile/service/api.dart';
import 'package:akunkeuangan_mobile/service/http_client.dart';
import 'package:akunkeuangan_mobile/service/report_source.dart';
import 'package:akunkeuangan_mobile/service/session_store.dart';
import 'package:akunkeuangan_mobile/store/app_store.dart';
import 'package:akunkeuangan_mobile/theme.dart';
import 'package:akunkeuangan_mobile/util/list_page.dart';
import 'package:akunkeuangan_mobile/util/report_model.dart';
import 'agent_fixtures.dart' show allowAgent, mockStorage;

/// Server tiruan dengan kontrak pagination: 60 transaksi, 30 kantong.
class _Server {
  final requests = <Uri>[];
  final accounts = [
    for (var i = 1; i <= 30; i++)
      {'id': i, 'name': 'Kantong $i', 'accountNumber': 'AKN$i', 'saldo': 100}
  ];
  bool reportAvailable = true;
  bool overviewAvailable = true;

  Iterable<Uri> of(String suffix) =>
      requests.where((uri) => uri.path.endsWith(suffix));

  Map<String, dynamic> _page(List<Map<String, dynamic>> all, Uri uri,
      [Map<String, dynamic>? summary]) {
    final page = int.parse(uri.queryParameters['page']!);
    final limit = int.parse(uri.queryParameters['limit']!);
    return {
      'data': all.skip((page - 1) * limit).take(limit).toList(),
      'pagination': {'page': page, 'limit': limit, 'total': all.length},
      if (summary != null) 'summary': summary,
    };
  }

  Future<http.Response> handle(http.Request request) async {
    final uri = request.url;
    requests.add(uri);
    final search = uri.queryParameters['search'] ?? '';
    http.Response reply(Object? body, [int status = 200]) =>
        http.Response(jsonEncode(body), status,
            headers: {'content-type': 'application/json'});
    if (uri.path.endsWith('/report')) {
      if (!reportAvailable) return reply({'status': 404}, 404);
      return reply({
        'data': {
          'days': 31,
          'count': 3,
          'income': 1000.5,
          'expense': 200.25,
          'previous_three_month_average': {'income': 900, 'expense': 150},
          'categories': [
            {
              'category_id': 2,
              'category_name': 'Gaji',
              'category_type': 1,
              'amount': 1000.5,
              'previous_three_month_average': 900
            },
            {
              'category_id': null,
              'category_name': null,
              'category_type': 2,
              'amount': 200.25,
              'previous_three_month_average': 150
            },
          ],
          'interval': 'day',
          'buckets': [
            {'date': '2026-12-01', 'income': 0, 'expense': 200.25}
          ],
          'mismatched': 1,
          'undated': 0,
          'invalid': 2,
        }
      });
    }
    if (uri.path.endsWith('/overview') && overviewAvailable) {
      return reply({
        'data': {
          'date': uri.queryParameters['date_to'],
          'daily': [
            {
              'date': uri.queryParameters['date_to'],
              'income': 0,
              'expense': 123456
            }
          ],
          'week': {'categories': []},
          'month': {
            'categories': [
              {
                'category_id': 17,
                'category_name': 'Makan',
                'category_type': 2,
                'amount': 123456
              }
            ]
          }
        }
      });
    }
    if (uri.path.endsWith('/overview') || uri.path.endsWith('/budget')) {
      return reply({'status': 404}, 404);
    }
    if (uri.path.contains('transaksikeuangan')) {
      final rows = [
        for (var i = 1; i <= 60; i++)
          if ('Belanja $i'.contains(search))
            {
              'id': i,
              'name': 'Belanja $i',
              'jenis': 2,
              'nominal': 10,
              'transactionDate': '2026-12-01T10:00:00',
              'category': i.isEven ? {'id': 17, 'category_name': 'Makan'} : null
            }
      ];
      if (!uri.queryParameters.containsKey('limit')) {
        return reply({'data': rows});
      }
      return reply(_page(rows, uri, {'income': 5000, 'expense': 123456}));
    }
    if (uri.path.contains('category')) {
      final type = uri.queryParameters['category_type'];
      final rows = [
        for (var i = 1; i <= 40; i++)
          if ((type == null || type == (i <= 10 ? '1' : '2')) &&
              'Kategori $i'.contains(search))
            {
              'id': i,
              'category_name': 'Kategori $i',
              'category_type': i <= 10 ? 1 : 2
            }
      ];
      return reply(uri.queryParameters.containsKey('limit')
          ? _page(rows, uri)
          : {'data': rows});
    }
    if (uri.path.contains('/user')) {
      return reply(_page([
        for (var i = 1; i <= 26; i++)
          if ('user$i@fixture'.contains(search))
            {'id': i, 'name': 'User $i', 'email': 'user$i@fixture'}
      ], uri));
    }
    final id = int.tryParse(uri.pathSegments.last);
    if (id != null) {
      return reply(accounts.where((row) => row['id'] == id).firstOrNull);
    }
    return reply(_page(
        [
          for (final row in accounts)
            if ('${row['name']}'.contains(search)) row
        ],
        uri,
        {'saldo': 3000}));
  }
}

/// Gagal cepat bila indikator muat tidak pernah selesai.
Future<void> _settle(WidgetTester tester) => tester.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 5));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Server server;
  late http.Client original;
  setUp(() {
    original = httpClient;
    mockStorage();
  });
  tearDown(() => httpClient = original);

  Future<void> start(WidgetTester tester, {int active = 1}) async {
    await tester.binding.setSurfaceSize(const Size(412, 4000));
    // Penyimpanan tiruan memakai waktu nyata; antreannya harus selesai di sini.
    await tester.runAsync(() async {
      await allowAgent();
      server = _Server();
      httpClient = MockClient(server.handle);
      AppStore.instance.invalidate();
      await AppStore.instance.load();
      AppStore.instance.setActiveAccount(active);
      await SessionStore.instance.storage.readAll();
    });
    server.requests.clear();
  }

  Future<void> show(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(
        MaterialApp(theme: lightTheme(), home: Material(child: screen)));
    await _settle(tester);
    expect(tester.takeException(), isNull);
  }

  testWidgets('transactions are searched, filtered and paged by the server',
      (tester) async {
    await start(tester);
    await show(tester, const TransaksiScreen());
    var query = server.of('/lists').first.queryParameters;
    expect(query, {
      'idAkun': '1',
      'sort_order': 'desc',
      'page': '1',
      'limit': '25',
    });
    expect(find.text('Ringkasan 60 transaksi sesuai filter'), findsOneWidget);
    expect(find.textContaining('123.456'), findsOneWidget);
    await tester.tap(find.text('Muat 25 lagi'));
    await _settle(tester);
    expect(find.text('50 dari 60 transaksi'), findsOneWidget);
    await tester.ensureVisible(find.text('Muat 10 lagi'));
    await _settle(tester);
    await tester.tap(find.text('Muat 10 lagi'));
    await _settle(tester);
    expect(find.text('Belanja 60'), findsOneWidget);
    expect(find.textContaining('dari 60'), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, 9000));
    await _settle(tester);
    // Tiga ketikan cepat menjadi satu permintaan.
    server.requests.clear();
    for (final text in ['B', 'Belanja', 'Belanja 6']) {
      await tester.enterText(find.byType(TextField).first, text);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(server.requests, isEmpty);
    await tester.pump(const Duration(milliseconds: 300));
    await _settle(tester);
    expect(server.requests, hasLength(1));
    expect(server.requests.single.queryParameters['search'], 'Belanja 6');
    expect(find.text('Ringkasan 2 transaksi sesuai filter'), findsOneWidget);

    await tester.tap(find.text('Pengeluaran').first);
    await _settle(tester);
    await tester.tap(find.text('Semua waktu'));
    await _settle(tester);
    await tester.tap(find.text('Bulanan'));
    await _settle(tester);
    final now = DateTime.now();
    String day(DateTime d) => d.toIso8601String().substring(0, 10);
    query = server.requests.last.queryParameters;
    expect(query['jenis'], '2');
    expect(query['date_from'], day(DateTime(now.year, now.month)));
    expect(query['date_to'], day(DateTime(now.year, now.month + 1, 0)));
  });

  testWidgets('dashboard asks for four rows and uses the server totals',
      (tester) async {
    await start(tester);
    await show(tester, const DashboardScreen());
    final lists = server.of('/lists').where((uri) => uri.hasQuery).toList();
    expect(
        lists.where((uri) => uri.path.contains('transaksikeuangan')).single
            .queryParameters['limit'],
        '4');
    expect(server.of('/overview'), hasLength(1));
    expect(find.textContaining('123.456'), findsWidgets);
    expect(find.text('Makan'), findsWidgets);
  });

  testWidgets('dashboard counts on the device when the server has no overview',
      (tester) async {
    await start(tester);
    server.overviewAvailable = false;
    await show(tester, const DashboardScreen());
    expect(find.text('Laporan bulan ini'), findsOneWidget);
    expect(find.text('Pengeluaran teratas'), findsOneWidget);
    expect(find.text('Anggaran'), findsNothing);
  });

  testWidgets('pocket total covers all pages; search reaches later pages',
      (tester) async {
    // Kantong 28 berada di luar halaman pertama.
    await start(tester, active: 28);
    final gate = await AppStore.instance.evaluateGate();
    expect(gate.status, GateStatus.ready);
    expect(gate.account!['name'], 'Kantong 28');

    await show(tester, const AccountScreen());
    expect(find.text('Total dari 30 kantong'), findsOneWidget);
    expect(find.text('Rp3.000'), findsOneWidget);
    expect(find.text('Kantong 30'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'Kantong 30');
    await tester.pump(const Duration(milliseconds: 350));
    await _settle(tester);
    expect(find.text('Kantong 30'), findsWidgets);
    expect(find.text('Total dari 30 kantong'), findsOneWidget,
        reason: 'The total must not follow the search');
  });

  testWidgets('categories and users use server search, type and pages',
      (tester) async {
    await start(tester);
    await show(tester, const KategoriScreen());
    expect(find.text('40 kategori di kantong ini'), findsOneWidget);
    expect(find.text('25 dari 40 kategori'), findsOneWidget);
    await tester.tap(find.textContaining('Pemasukan (').first);
    await _settle(tester);
    expect(server.requests.last.queryParameters['category_type'], '1');
    expect(find.text('Kategori 11'), findsNothing);

    await show(tester, const UsersScreen());
    expect(find.text('25 dari 26 pengguna'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'user26');
    await tester.pump(const Duration(milliseconds: 350));
    await _settle(tester);
    expect(find.text('User 26'), findsOneWidget);
  });

  testWidgets('a saved transaction makes the cached balance stale',
      (tester) async {
    await start(tester);
    await AppStore.instance.load();
    expect(server.requests, isEmpty);
    AppStore.instance.invalidateData('1');
    await AppStore.instance.load();
    expect(server.requests, hasLength(1));
  });

  testWidgets('report reads server totals and drills into both category kinds',
      (tester) async {
    await start(tester);
    final source = ApiReportSource('1');
    final range = ReportRange(ReportPeriod.month, DateTime(2026, 12, 9));
    final summary = await source.summary(range);
    expect(server.requests.single.queryParameters,
        {'idAkun': '1', 'date_from': '2026-12-01', 'date_to': '2026-12-31'});
    expect((summary.income, summary.expense, summary.count, summary.net),
        (1000.5, 200.25, 3, 800.25));
    expect((summary.mismatches, summary.invalidRows), (1, 2));
    expect(summary.previousAverage, {1: 900, 2: 150});
    expect(summary.buckets.single.label, '1/12');
    expect(summary.categories.map((c) => c.name), ['Gaji', 'Tanpa kategori']);

    final known = await source.transactions(range,
        direction: 2, categoryKey: '17', page: 2);
    expect(known.total, 60);
    expect(server.requests.last.queryParameters['category_id'], '17');

    server.requests.clear();
    final key = summary.categories.last.key;
    final other = await source.summary(range, direction: 2, categoryKey: key);
    final rows =
        await source.transactions(range, direction: 2, categoryKey: key);
    expect((other.count, other.expense), (30, 300));
    expect(other.previousAverage[2], 150);
    expect((rows.total, rows.rows.length), (30, 25));
    expect(server.of('/lists'), hasLength(1));
  });

  testWidgets('a server without the report endpoint is totalled on the device',
      (tester) async {
    await start(tester);
    server.reportAvailable = false;
    final source = ApiReportSource('1');
    final range = ReportRange(ReportPeriod.month, DateTime(2026, 12));
    expect((await source.summary(range)).expense, 600);
    await source.summary(range.shifted(-1));
    expect(server.of('/report'), hasLength(1));
    expect(server.of('/lists').where((u) => u.path.contains('transaksi')),
        hasLength(1));
  });

  test('a server without pagination is filtered on the device', () async {
    httpClient = MockClient((_) async => http.Response(
        jsonEncode({
          'data': [
            {
              'id': 1,
              'name': 'Gaji',
              'jenis': 1,
              'nominal': 1000,
              'transactionDate': '2026-12-01T00:00:00'
            },
            {
              'id': 2,
              'name': 'Makan',
              'jenis': 2,
              'nominal': 20,
              'transactionDate': '2026-12-31T23:59:59'
            },
            {
              'id': 3,
              'name': 'Makan',
              'jenis': 2,
              'nominal': 5,
              'transactionDate': '2027-01-01T00:00:00'
            },
            {
              'id': 4,
              'name': 'Makan',
              'jenis': 2,
              'nominal': 7,
              'transactionDate': null
            },
          ]
        }),
        200,
        headers: {'content-type': 'application/json'}));
    final all = await api.pageTransaksi('1', limit: 2);
    expect(all.total, 4);
    expect(all.rows.map((row) => row['id']), [3, 2]);
    expect(all.summary, {'income': 1000, 'expense': 32});
    final december = await api.pageTransaksi('1',
        search: 'MAKAN', start: DateTime(2026, 12), end: DateTime(2027));
    expect(december.rows.single['id'], 2);
  });

  test('older responses never replace newer results; errors can be retried',
      () async {
    final replies = [for (var i = 0; i < 4; i++) Completer<ListPage>()];
    var calls = 0;
    final list = PagedList((_) => replies[calls++].future);
    final first = list.reload(), second = list.reload();
    replies[1].complete(const ListPage([
      {'id': 2}
    ], 60));
    await second;
    replies[0].complete(const ListPage([
      {'id': 1}
    ], 1));
    await first;
    expect((list.rows.single['id'], list.total), (2, 60));

    final more = list.loadMore();
    replies[2].completeError(StateError('offline'));
    await more;
    expect(list.moreError, isNotNull);
    expect(list.rows, hasLength(1));
    final retry = list.loadMore();
    replies[3].complete(const ListPage([
      {'id': 2},
      {'id': 3}
    ], 60));
    await retry;
    expect(list.rows.map((row) => row['id']), [2, 3]);
    list.dispose();
  });
}
