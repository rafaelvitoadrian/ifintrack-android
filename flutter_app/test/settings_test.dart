import 'dart:convert';
import 'package:akunkeuangan_mobile/config.dart';
import 'package:akunkeuangan_mobile/screens/pengaturan_screen.dart';
import 'package:akunkeuangan_mobile/service/access_store.dart';
import 'package:akunkeuangan_mobile/service/debug_log.dart';
import 'package:akunkeuangan_mobile/service/http_client.dart';
import 'package:akunkeuangan_mobile/service/session_store.dart';
import 'package:akunkeuangan_mobile/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'agent_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late final session = SessionStore.instance;
  setUp(() {
    mockStorage();
    final previous = httpClient;
    final previousCheck = requestPermissionCheck;
    requestPermissionCheck = AccessStore.instance.allowsRequest;
    addTearDown(() {
      httpClient = previous;
      requestPermissionCheck = previousCheck;
    });
  });

  Future<void> show(WidgetTester t,
      {bool logging = true, VoidCallback? logout}) async {
    await t.pumpWidget(const SizedBox());
    await allowAgent(logging: logging);
    await session.setDebugMode(false);
    await t.pumpWidget(MaterialApp(
        theme: lightTheme(),
        home: Scaffold(body: PengaturanScreen(onLogout: logout ?? () {}))));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    final control = find.text(label);
    await t.ensureVisible(control);
    await t.pumpAndSettle();
    await t.tap(control);
    await t.pumpAndSettle();
  }

  test('only HTTPS origins without credentials or paths are accepted', () {
    for (final raw in [
      'http://a.test',
      'fake',
      'https://',
      'https://a.test:65536',
      'https://a.test:0',
      'https://u:p@a.test',
      'https://a.test/?key=secret',
      'https://a.test#x',
      'https://a.test/..',
      'https://a.test/v1',
      'https://a test',
      'https://a..test',
      'https://@a.test'
    ]) {
      expect(SessionStore.httpsOrigin(raw), isNull, reason: raw);
    }
    expect(SessionStore.httpsOrigin(' HTTPS://Server.test:8443/ '),
        'https://server.test:8443');
  });

  testWidgets(
      'settings respect permissions across logout, reset and server changes',
      (t) async {
    DebugLog.instance.start();
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    // ordinary users can change theme and cancel reset without diagnostics
    var exits = 0;
    await show(t, logging: false, logout: () => exits++);
    expect(find.text('Koneksi'), findsNothing);
    expect(find.text('Diagnostik'), findsNothing);
    expect(find.text('fixture-user'), findsOneWidget);
    await tap(t, 'Gelap');
    expect((await session.storage.readAll())['akun.ui.theme'], 'dark');
    await tap(t, 'Atur ulang pengaturan');
    await tap(t, 'Batal');
    expect(session.isLoggedIn, isTrue);
    expect(session.themeMode, 'dark');
    await tap(t, 'Keluar');
    expect(exits, 1);
    await tap(t, 'Atur ulang pengaturan');
    await tap(t, 'Atur ulang');
    expect(session.isLoggedIn, isFalse);
    expect(session.identity, isEmpty);
    expect(session.host, Cfg.defaultHost);
    expect(session.aiHost, Cfg.defaultAiHost);
    expect(session.themeMode, 'light');
    expect((await session.storage.readAll()).containsKey('akun.session.token'),
        isFalse);

    // probe uses edited address without auth, changing server requires confirmation
    await show(t);
    final oldHost = session.host;
    final requests = <http.Request>[];
    httpClient = MockClient((r) async {
      requests.add(r);
      return http.Response('private response', 401);
    });
    await tap(t, 'Koneksi');
    final field = find.widgetWithText(TextField, 'Alamat server');
    await t.enterText(field, 'http://wrong.test');
    await t.pumpAndSettle();
    await tap(t, 'Simpan alamat server');
    expect(find.textContaining('Gunakan alamat HTTPS'), findsOneWidget);
    expect(session.host, oldHost);
    await t.enterText(field, 'https://next.fixture.test/');
    await t.pumpAndSettle();
    await tap(t, 'Uji koneksi');
    expect(requests.single.url.host, 'next.fixture.test');
    expect(requests.single.headers['Authorization'], isNull);
    expect(find.textContaining('private response'), findsNothing);
    expect(session.host, oldHost);
    await tap(t, 'Simpan alamat server');
    await tap(t, 'Batal');
    expect(session.host, oldHost);
    expect(session.token, 'fixture-token');
    await tap(t, 'Simpan alamat server');
    await tap(t, 'Ganti dan keluar');
    expect(session.host, 'https://next.fixture.test');
    expect(session.token, isEmpty);
    expect(find.text('Diagnostik'), findsNothing);

    // session and service checks never render or log response bodies
    await show(t);
    httpClient = MockClient((r) async => http.Response(
        r.url.path == Cfg.akunTest
            ? 'private-principal'
            : jsonEncode({'status': 'private-health'}),
        200,
        headers: {'content-type': 'application/json'}));
    await tap(t, 'Diagnostik');
    await tap(t, 'Mode debug');
    expect(session.showRawJson, isFalse);
    await tap(t, 'Tampilkan JSON');
    expect(session.showRawJson, isTrue);
    await tap(t, 'Periksa sesi');
    expect(find.text('Sesi masih aktif.'), findsOneWidget);
    await tap(t, 'Periksa layanan');
    expect(find.textContaining('belum dapat dipastikan'), findsOneWidget);
    expect(find.textContaining('private-'), findsNothing);
    expect(DebugLog.instance.entries, hasLength(2));
    expect(DebugLog.instance.entries.every((e) => e.response == null), isTrue);
    await tap(t, 'Mode debug');
    expect(session.debugMode, isFalse);
    expect(session.showRawJson, isFalse);
    expect(DebugLog.instance.isEmpty, isTrue);
    await tap(t, 'Mode debug');
    await tap(t, 'Log API (0)');
    expect(find.text('Cari di log'), findsOneWidget);
    await session.clearSession();
    await t.pumpAndSettle();
    expect(find.text('Cari di log'), findsNothing);
    expect(find.text('Log tidak lagi tersedia.'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(session.debugMode, isFalse);
    expect(find.text('Mode debug'), findsNothing);

    // Tebby can be disabled and restored, stale confirmation cannot change it
    await show(t);
    await tap(t, 'Koneksi');
    await tap(t, 'Nonaktifkan Tebby');
    await tap(t, 'Nonaktifkan');
    expect(session.aiHost, isEmpty);
    await t.tap(find.text('Gunakan bawaan').last);
    await t.pumpAndSettle();
    await tap(t, 'Simpan alamat Tebby');
    await tap(t, 'Simpan');
    expect(session.aiHost, Cfg.defaultAiHost);
    await tap(t, 'Nonaktifkan Tebby');
    httpClient = MockClient((_) async => http.Response('[]', 200,
        headers: {'content-type': 'application/json'}));
    await AccessStore.instance.load();
    await t.pumpAndSettle();
    await tap(t, 'Nonaktifkan');
    expect(session.aiHost, Cfg.defaultAiHost);
    expect(find.text('Koneksi'), findsNothing);
  });
}
