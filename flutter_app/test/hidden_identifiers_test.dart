import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:akunkeuangan_mobile/screens/users_screen.dart';
import 'package:akunkeuangan_mobile/screens/debug_log_screen.dart';
import 'package:akunkeuangan_mobile/service/access_store.dart';
import 'package:akunkeuangan_mobile/service/diagnostics.dart';
import 'package:akunkeuangan_mobile/service/debug_log.dart';
import 'package:akunkeuangan_mobile/service/http_client.dart';
import 'package:akunkeuangan_mobile/service/session_store.dart';
import 'package:akunkeuangan_mobile/theme.dart';
import 'package:akunkeuangan_mobile/widgets/ai_activity.dart';
import 'agent_fixtures.dart' show mockStorage, allowAgent;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(mockStorage);
  test(
      'display sanitization removes nested identifiers without changing API data or amounts',
      () {
    final record = {
      'id': 919191,
      'transactionId': 828282,
      'account_id': 'private-account',
      'idTransaksi': 737373,
      'nominal': 25000,
      'name': 'Belanja',
      'identity': 'user@example.test',
      'accountNumber': 'RVA003',
      'category': {'ident': 646464, 'category_name': 'Kebutuhan rumah'},
      'rows': [
        {'identRevision': 555555, 'amount': 10000}
      ],
    };
    final visible = visibleDiagnosticValue(record) as Map;
    final encoded = jsonEncode(visible);
    for (final value in [
      '919191',
      '828282',
      'private-account',
      '737373',
      '646464',
      '555555'
    ]) {
      expect(encoded, isNot(contains(value)));
    }
    expect(visible['nominal'], 25000);
    expect(visible['accountNumber'], 'RVA003');
    expect(visible['identity'], 'user@example.test');
    expect(record['id'], 919191);
    expect((record['category'] as Map)['ident'], 646464);
    for (final label in [
      'ID transaksi',
      'Account ID',
      'accountId',
      'id_kategori',
      'identRevision',
      'request-id'
    ]) {
      expect(isInternalIdentifier(label), isTrue, reason: label);
    }
    expect(isInternalIdentifier('Identitas'), isFalse);
    expect(isInternalIdentifier('Saldo'), isFalse);
    final url = visibleDiagnosticUrl(
        'https://fixture.test/api/v2/user/919191?idAkun=828282&page=2');
    expect(url, isNot(contains('919191')));
    expect(url, isNot(contains('828282')));
    expect(url, contains('page=2'));
    expect(visibleDiagnosticUrl('/api/v1/akunkeuangan/919191'),
        isNot(contains('919191')));
  });

  testWidgets(
      'logging users choose profiles by name and API still receives identifiers',
      (tester) async {
    final original = httpClient;
    addTearDown(() => httpClient = original);
    final originalPermissionCheck = requestPermissionCheck;
    requestPermissionCheck = AccessStore.instance.allowsRequest;
    addTearDown(() => requestPermissionCheck = originalPermissionCheck);
    tester.view.physicalSize = const Size(600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Map<String, dynamic>? submitted;
    httpClient = MockClient((request) async {
      Object response = [];
      if (request.url.path.endsWith('fetchAuthorizedPermissionProfiles')) {
        response = [
          {
            'identPermissionProfile': 718271,
            'name': 'Kasir',
            'userRoles': [
              {
                'userRoleFunctions': [
                  for (final name in ['UserAccount', 'API Logging'])
                    {
                      'function': {'functionName': name},
                      'accessLevel': {'accessLevelName': 'Approve'}
                    },
                ]
              }
            ],
          }
        ];
      } else if (request.method == 'POST') {
        submitted = jsonDecode(request.body) as Map<String, dynamic>;
      } else {
        response = [
          {
            'ident': 642164,
            'name': 'Pengguna uji',
            'email': 'uji@example.test',
            'username': 'uji'
          }
        ];
      }
      return http.Response(jsonEncode(response), 200,
          headers: {'content-type': 'application/json'});
    });
    await tester.runAsync(() async {
      await SessionStore.instance.setSession('fixture-token', 'fixture-user');
      await SessionStore.instance.setDebugMode(true);
      await SessionStore.instance.setShowRawJson(true);
      await AccessStore.instance.load();
    });
    for (final theme in [lightTheme(), darkTheme()]) {
      await tester.pumpWidget(
          MaterialApp(theme: theme, home: const Scaffold(body: UsersScreen())));
      await tester.pumpAndSettle();
      expect(find.textContaining('642164'), findsNothing);
      await tester.tap(find.text('Pengguna uji'));
      await tester.pumpAndSettle();
      expect(find.text('Detail pengguna'), findsOneWidget);
      expect(find.text('ID'), findsNothing);
      expect(find.textContaining('642164'), findsNothing);
      await tester.tap(find.text('Tutup'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Tambah'), -200,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tambah'));
      await tester.pumpAndSettle();
      expect(find.text('ID profil izin'), findsNothing);
      await tester.enterText(
          find.widgetWithText(TextField, 'Email * (identitas login)'),
          'baru@example.test');
      await tester.enterText(
          find.widgetWithText(TextField, 'Password *'), 'fixture-password');
      await tester.ensureVisible(find.text('Profil izin'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profil izin'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Kasir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kasir'));
      await tester.pumpAndSettle();
      expect(find.textContaining('718271'), findsNothing);
      await tester.tap(find.text('Buat user'));
      await tester.pumpAndSettle();
      expect(submitted?['permissionProfiles'], [
        {'identPermissionProfile': 718271}
      ]);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets(
      'debug log expansion, URL copy and activity copy never expose record identifiers',
      (tester) async {
    final original = httpClient;
    addTearDown(() => httpClient = original);
    await tester.runAsync(() async {
      await allowAgent(logging: true);
      await SessionStore.instance.setDebugMode(true);
    });
    String? copied;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData')
        copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    DebugLog.instance.start();
    DebugLog.instance.clear();
    await tester.pumpWidget(
        MaterialApp(theme: darkTheme(), home: const DebugLogScreen()));
    httpLogController.add(const HttpLogEntry(
        method: 'GET',
        path: '/api/v2/user/642164',
        url: 'https://fixture.test/api/v2/user/642164?idAkun=718271',
        target: 'backend',
        status: 200,
        ms: 12,
        ok: true,
        response: {
          'id': 642164,
          'accountId': 718271,
          'name': 'Pengguna uji',
          'nominal': 25000
        }));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ExpansionTile));
    await tester.pumpAndSettle();
    expect(find.textContaining('642164'), findsNothing);
    expect(find.textContaining('718271'), findsNothing);
    expect(find.textContaining('25000'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Salin URL'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Salin URL'));
    expect(copied, isNotNull);
    expect(copied, isNot(contains('642164')));
    expect(copied, isNot(contains('718271')));
    final activity = AiActivity()
      ..step('request', 'Memuat transaksi', 'ID transaksi: 642164');
    expect(activity.transcript, isNot(contains('642164')));
    expect(safeErrorText('Transaksi ID: 642164 tidak ditemukan'),
        isNot(contains('642164')));
    expect(tester.takeException(), isNull);
    DebugLog.instance.clear();
  });
}
