import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:akunkeuangan_mobile/screens/account_screen.dart';
import 'package:akunkeuangan_mobile/screens/kategori_screen.dart';
import 'package:akunkeuangan_mobile/screens/transaksi_screen.dart';
import 'package:akunkeuangan_mobile/screens/users_screen.dart';
import 'package:akunkeuangan_mobile/service/access_store.dart';
import 'package:akunkeuangan_mobile/service/http_client.dart';
import 'package:akunkeuangan_mobile/service/session_store.dart';
import 'package:akunkeuangan_mobile/store/app_store.dart';
import 'package:akunkeuangan_mobile/theme.dart';
import 'agent_fixtures.dart' show allowAgent, mockStorage;

Future<void> _settle(WidgetTester tester) => tester.pumpAndSettle(
    const Duration(milliseconds: 100),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 5));

/// Penyimpanan ditulis berurutan. Antreannya harus berakhir di zona waktu
/// nyata; bila tidak, tes berikutnya menunggu waktu semu yang sudah berhenti.
Future<void> _finishWrites(WidgetTester tester) async {
  Future<void> turn() async {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump();
  }

  for (var i = 0; i < 10; i++) {
    await turn();
  }
  var saved = false;
  await tester.runAsync(() async {
    SessionStore.instance.storage
        .delete('akun.active.id')
        .then((_) => saved = true);
  });
  for (var i = 0; i < 50 && !saved; i++) {
    await turn();
  }
  expect(saved, isTrue);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late http.Client original;
  late bool Function(String, String, String)? originalCheck;
  late Map<String, List<Map<String, dynamic>>> tables;
  final deletes = <String>[];
  var status = 200;

  setUp(() {
    original = httpClient;
    // Dipasang main.dart di aplikasi.
    originalCheck = requestPermissionCheck;
    requestPermissionCheck = AccessStore.instance.allowsRequest;
    mockStorage();
    deletes.clear();
    status = 200;
    tables = {
      'akunkeuangan': [
        {'id': 1, 'name': 'Harian', 'accountNumber': 'AKN1', 'saldo': 100},
        {'id': 2, 'name': 'Kosong', 'accountNumber': 'AKN2', 'saldo': 0},
      ],
      'category': [
        {'id': 7, 'category_name': 'Makan', 'category_type': 2}
      ],
      'transaksikeuangan': [
        {
          'id': 9,
          'name': 'Bakso',
          'jenis': 2,
          'nominal': 15000,
          'transactionDate': '2026-12-01T10:00:00',
          'category': null
        }
      ],
      'user': [
        {'id': 4, 'name': 'Saya', 'email': 'fixture-user'},
        // Pengguna aktif biasa: aplikasi dulu menolaknya sebelum bertanya.
        {
          'id': 5,
          'name': 'Budi',
          'email': 'budi@fixture',
          'revisionState': {'name': 'Ready', 'ready': true},
          'revisionEffectiveFrom': '2026-01-01T00:00:00'
        },
      ],
    };
  });
  tearDown(() {
    httpClient = original;
    requestPermissionCheck = originalCheck;
  });

  Future<http.Response> handle(http.Request request) async {
    http.Response reply(Object? body, [int code = 200]) =>
        http.Response(jsonEncode(body), code,
            headers: {'content-type': 'application/json'});
    final segments = request.url.pathSegments;
    final rows = tables[segments[2]]!;
    if (request.method == 'DELETE') {
      deletes.add(request.url.path);
      if (status != 200) {
        return reply({'status': status, 'error': 'Conflict'}, status);
      }
      rows.removeWhere((row) => '${row['id']}' == segments.last);
      return reply(true);
    }
    final query = request.url.queryParameters;
    if (query.containsKey('limit')) {
      return reply({
        'data': rows,
        'pagination': {'page': 1, 'limit': 25, 'total': rows.length},
        'summary': {'saldo': 100, 'income': 0, 'expense': 15000}
      });
    }
    final id = query['idC'] ?? query['idTk'] ?? segments.last;
    final row = rows.where((row) => '${row['id']}' == id).firstOrNull;
    return reply(row ?? {'data': rows});
  }

  Future<void> show(WidgetTester tester, Widget screen,
      {bool writes = true, String? users}) async {
    await tester.binding.setSurfaceSize(const Size(412, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(() async {
      await allowAgent(writes: writes, users: users);
      httpClient = MockClient(handle);
      AppStore.instance.ensureSession();
      AppStore.instance.invalidate();
      AppStore.instance.setActiveAccount(1);
      await SessionStore.instance.storage.readAll();
    });
    await tester.pumpWidget(MaterialApp(
        theme: lightTheme(), home: Scaffold(body: Material(child: screen))));
    await _settle(tester);
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).last);
    await _settle(tester);
  }

  testWidgets('a transaction is deleted only after confirmation',
      (tester) async {
    await show(tester, const TransaksiScreen());
    await tapText(tester, 'Bakso');
    await tapText(tester, 'Hapus');
    expect(find.text('Hapus transaksi?'), findsOneWidget);
    await tapText(tester, 'Batal');
    expect(deletes, isEmpty);

    final revision = AppStore.instance.dataRevision;
    await tapText(tester, 'Bakso');
    await tapText(tester, 'Hapus');
    await tapText(tester, 'Hapus');
    expect(deletes, ['/api/v1/transaksikeuangan/9']);
    expect(find.text('Bakso'), findsNothing);
    expect(find.text('Transaksi dihapus.'), findsOneWidget);
    expect(AppStore.instance.dataRevision, greaterThan(revision),
        reason: 'Balances and the dashboard must be read again');
  });

  testWidgets('a category in use explains why it cannot be deleted',
      (tester) async {
    await show(tester, const KategoriScreen());
    status = 409;
    await tapText(tester, 'Makan');
    await tapText(tester, 'Hapus');
    await tapText(tester, 'Hapus');
    expect(find.textContaining('Kategori masih dipakai transaksi'),
        findsOneWidget);
    expect(find.text('Makan'), findsOneWidget);
    status = 200;
    await tapText(tester, 'Makan');
    await tapText(tester, 'Hapus');
    await tapText(tester, 'Hapus');
    expect(deletes, ['/api/v1/category/7', '/api/v1/category/7']);
    expect(find.text('Makan'), findsNothing);
  });

  testWidgets('deleting the active pocket clears the selection',
      (tester) async {
    await show(tester, const AccountScreen());
    await tester.tap(find.byTooltip('Kelola Kosong'));
    await _settle(tester);
    await tapText(tester, 'Hapus');
    await tapText(tester, 'Hapus');
    expect(find.text('Kosong'), findsNothing);
    expect(AppStore.instance.activeAccountId, 1);

    status = 409;
    await tester.tap(find.byTooltip('Kelola Harian'));
    await _settle(tester);
    await tapText(tester, 'Hapus');
    await tapText(tester, 'Hapus');
    expect(find.textContaining('Kantong masih berisi'), findsOneWidget);
    expect(AppStore.instance.activeAccountId, 1);

    status = 200;
    await tester.tap(find.byTooltip('Kelola Harian'));
    await _settle(tester);
    await tapText(tester, 'Hapus');
    await tapText(tester, 'Hapus');
    expect(AppStore.instance.activeAccountId, isNull);
    expect(deletes.last, '/api/v1/akunkeuangan/1');
    await _finishWrites(tester);
  });

  testWidgets('an ordinary user is deleted by the server, never oneself',
      (tester) async {
    await show(tester, const UsersScreen(), users: 'Approve');
    await tester.tap(find.byTooltip('Kelola Saya'));
    await _settle(tester);
    expect(find.text('Hapus'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await _settle(tester);
    await tester.tap(find.byTooltip('Kelola Budi'));
    await _settle(tester);
    await tapText(tester, 'Hapus');
    await tapText(tester, 'Hapus');
    expect(deletes, ['/api/v2/user/5']);
    expect(find.text('Budi'), findsNothing);
  });

  testWidgets('delete is hidden without the required access level',
      (tester) async {
    await show(tester, const UsersScreen(), users: 'Initiate');
    await tester.tap(find.byTooltip('Kelola Budi'));
    await _settle(tester);
    expect(find.text('Ubah'), findsOneWidget);
    expect(find.text('Hapus'), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await _settle(tester);

    await show(tester, const TransaksiScreen(), writes: false);
    await tapText(tester, 'Bakso');
    expect(find.text('Detail transaksi'), findsOneWidget);
    expect(find.text('Hapus'), findsNothing);
  });
}
