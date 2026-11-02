import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:akunkeuangan_mobile/service/access_store.dart';
import 'package:akunkeuangan_mobile/service/ai_chat_service.dart';
import 'package:akunkeuangan_mobile/service/http_client.dart';
import 'package:akunkeuangan_mobile/service/session_store.dart';
import 'package:akunkeuangan_mobile/screens/ai_screen.dart';
import 'package:akunkeuangan_mobile/theme.dart';
import 'package:akunkeuangan_mobile/widgets/ai_activity.dart';

class NoFiles extends PathProviderPlatform {
  @override
  Future<String?> getApplicationSupportPath() async => null;
}

List<Map<String, dynamic>> profiles() => [
      {
        'userRoles': [
          {
            'userRoleFunctions': [
              for (final name in [
                'AI Chatbot',
                'AkunKeuangan',
                'Category',
                'Transaction',
                // This matrix explicitly checks the diagnostic process sheet.
                'API Logging'
              ])
                {
                  'function': {'functionName': name},
                  'accessLevel': {'accessLevelName': 'Approve'}
                }
            ]
          }
        ]
      }
    ];

class FakeAi extends AiChatService {
  Completer<Map<String, dynamic>>? pending;
  int writes = 0;
  @override
  Future<Map<String, dynamic>> ask(String q, List<Map<String, String>> h,
      {required void Function(String, String, String) onActivity}) {
    onActivity('context', 'Membaca data rekening', 'Rekening 1 dari 2');
    onActivity('provider', 'Menunggu respons AI', '');
    return (pending = Completer<Map<String, dynamic>>()).future;
  }

  @override
  void cancel() {
    final turn = pending;
    if (turn != null && !turn.isCompleted) turn.completeError(AiCancelled());
  }

  @override
  Future<Map<String, dynamic>> prepare(Map<String, dynamic> action) async => {
        'tool': 'create_account',
        'title': 'Buat akun keuangan',
        'scopeLabel': 'Kas Harian',
        'entries': [
          ['Nama', 'Kas Harian']
        ],
        'fingerprint': 'fixture',
        'expiresAt': DateTime.now()
            .add(const Duration(minutes: 10))
            .millisecondsSinceEpoch
      };
  @override
  Future<Map<String, dynamic>> execute(
      Map<String, dynamic> p, String id) async {
    writes++;
    return {'ok': true, 'message': 'Perubahan tersimpan (fixture).'};
  }
}

Future<void> capture(WidgetTester t, String name) async {
  if (!const bool.fromEnvironment('CAPTURE_PREVIEW')) return;
  final boundary = t.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('capture-chat')));
  await t.runAsync(() async {
    final img = await boundary.toImage(pixelRatio: 2);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    final out = File('build/qa/$name.png');
    await out.parent.create(recursive: true);
    await out.writeAsBytes(bytes!.buffer.asUint8List());
    img.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    PathProviderPlatform.instance = NoFiles();
    FlutterSecureStorage.setMockInitialValues({});
    await (FontLoader('Poppins')
          ..addFont(rootBundle.load('assets/fonts/Poppins-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Poppins-SemiBold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  testWidgets(
      'NDJSON chat contract, permission gates, responsive process sheet and approval lock',
      (t) async {
    final original = httpClient;
    httpClient = MockClient((req) async => http.Response(
        jsonEncode(req.url.path.endsWith('fetchAuthorizedPermissionProfiles')
            ? profiles()
            : {
                'enabled': true,
                'mastraEnabled': false,
                'active': {'ready': true, 'model': 'deepseek-v4.1-flash'}
              }),
        200,
        headers: {'content-type': 'application/json'}));
    addTearDown(() => httpClient = original);
    await t.runAsync(() async {
      await SessionStore.instance.setHost('http://127.0.0.1:9091');
      await SessionStore.instance.setAiHost('https://gateway.fixture.test');
      await SessionStore.instance.setSession('fixture-token', 'fixture');
      await AccessStore.instance.load();
    });
    String? wire;
    final service = AiChatService(
        clientFactory: () => MockClient((req) async {
              wire = req.body;
              return http.Response(
                  '${jsonEncode({
                        'type': 'activity',
                        'key': 'context',
                        'label': 'Membaca data rekening',
                        'detail': 'Rekening 1 dari 1'
                      })}\n${jsonEncode({
                        'type': 'result',
                        'data': {
                          'answer': 'Jawaban **uji**',
                          'actions': [],
                          'model': 'deepseek-v4.1-flash'
                        }
                      })}\n',
                  200,
                  headers: {'content-type': 'application/x-ndjson'});
            }));
    final events = <String>[];
    debugPrint('Chat QA service contract');
    final result = await t.runAsync(
        () => service.ask('Halo', [], onActivity: (k, l, d) => events.add(k)));
    expect(result!['answer'], 'Jawaban **uji**');
    expect(events, ['context']);
    expect(jsonDecode(wire!)['token'], 'fixture-token');
    expect(wire!.contains('tip_'), isFalse);
    var providerCalls = 0;
    final denied = AiChatService(clientFactory: () {
      providerCalls++;
      return MockClient((r) async => http.Response('', 200));
    });
    await t.runAsync(
        () => SessionStore.instance.setSession('other-fixture', 'fixture'));
    await expectLater(denied.ask('Halo', [], onActivity: (_, __, ___) {}),
        throwsA(isA<Exception>()));
    expect(providerCalls, 0);
    await AccessStore.instance.load();
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    t.view.devicePixelRatio = 1;
    for (final size in [
      const Size(320, 568),
      const Size(360, 800),
      const Size(800, 360)
    ])
      for (final dark in [false, true])
        for (final scale in [1.0, 1.8]) {
          debugPrint('Chat QA layout $size dark=$dark scale=$scale');
          await t.pumpWidget(const SizedBox());
          await t.runAsync(() => SessionStore.instance
              .setSession('ui-$size-$dark-$scale', 'fixture'));
          await AccessStore.instance.load();
          t.view.physicalSize = size;
          final fake = FakeAi();
          await t.pumpWidget(RepaintBoundary(
              key: const ValueKey('capture-chat'),
              child: MaterialApp(
                  theme: dark ? darkTheme() : lightTheme(),
                  builder: (c, child) => MediaQuery(
                      data: MediaQuery.of(c)
                          .copyWith(textScaler: TextScaler.linear(scale)),
                      child: child!),
                  home: AiScreen(
                      key: ValueKey('$size$dark$scale'), service: fake))));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          await t.enterText(find.byType(TextField), 'Ringkas pengeluaran');
          await t.tap(find.byTooltip('Kirim pesan'));
          await t.pumpAndSettle();
          expect(find.text('Izinkan analisis keuangan dengan AI?'),
              findsOneWidget);
          expect(fake.pending, isNull,
              reason: 'No financial context is read or sent before consent');
          await t.ensureVisible(find.text('Batal'));
          await t.tap(find.text('Batal'));
          await t.pumpAndSettle();
          expect(fake.pending, isNull,
              reason: 'Cancelling consent must not call chat');
          await t.tap(find.byTooltip('Kirim pesan'));
          await t.pumpAndSettle();
          await t.ensureVisible(find.text('Izinkan & lanjutkan'));
          await t.tap(find.text('Izinkan & lanjutkan'));
          await t.pumpAndSettle();
          expect(find.text('Menunggu respons AI'), findsOneWidget);
          expect(fake.writes, 0);
          await t.tap(find.text('Menunggu respons AI'));
          await t.pumpAndSettle();
          expect(find.text('Detail proses'), findsOneWidget);
          await t.scrollUntilVisible(find.text('Rekening 1 dari 2'), 80,
              scrollable: find
                  .descendant(
                      of: find.byType(AiActivitySheet),
                      matching: find.byType(Scrollable))
                  .first);
          expect(find.text('Rekening 1 dari 2'), findsOneWidget);
          expect(t.takeException(), isNull);
          if (size.width == 360 && scale == 1)
            await capture(t, 'chat-process-${dark ? 'dark' : 'light'}');
          await t.tap(find.byTooltip('Tutup detail proses'));
          await t.pumpAndSettle();
          fake.pending!.complete({
            'answer':
                '## Ringkasan\n\n**Pengeluaran** Rp25.000.\n\n- Data telah diperiksa.',
            'actions': [],
            'model': 'deepseek-v4.1-flash',
            'stats': {'partial': true}
          });
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
          if (size.width == 360 && scale == 1)
            await capture(t, 'chat-answer-${dark ? 'dark' : 'light'}');
          // An unexecuted proposal requires explicit approval; asking alone never writes.
          await t.enterText(find.byType(TextField), 'Buat akun Kas Harian');
          await t.tap(find.byTooltip('Kirim pesan'));
          await t.pumpAndSettle();
          fake.pending!.complete({
            'answer': 'Periksa usulan berikut.',
            'actions': [
              {
                'tool': 'create_account',
                'arguments': {'name': 'Kas Harian', 'accountType': 1}
              }
            ]
          });
          await t.pumpAndSettle();
          expect(fake.writes, 0);
          expect(find.text('Setujui & simpan'), findsOneWidget);
          await t.ensureVisible(find.text('Tolak'));
          await t.tap(find.text('Tolak'));
          await t.pumpAndSettle();
          expect(fake.writes, 0);
          expect(t.takeException(), isNull);
          if (size.width == 360 && !dark && scale == 1.0) {
            await t.enterText(
                find.byType(TextField), 'Buat rekening fixture kedua');
            await t.tap(find.byTooltip('Kirim pesan'));
            await t.pumpAndSettle();
            fake.pending!.complete({
              'answer': 'Usulan fixture kedua.',
              'actions': [
                {
                  'tool': 'create_account',
                  'arguments': {'name': 'Fixture kedua', 'accountType': 1}
                }
              ]
            });
            await t.pumpAndSettle();
            expect(fake.writes, 0);
            await t.ensureVisible(find.text('Setujui & simpan'));
            await t.tap(find.text('Setujui & simpan'));
            await t.pumpAndSettle();
            expect(fake.writes, 1);
            expect(find.text('Perubahan tersimpan (fixture).'), findsOneWidget);
          }
          // Stop closes the current response and leaves the composer usable.
          await t.enterText(find.byType(TextField), 'Coba lagi');
          await t.tap(find.byTooltip('Kirim pesan'));
          await t.pumpAndSettle();
          await t.tap(find.byTooltip('Hentikan respons'));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
        }
    await t.pumpWidget(const SizedBox());
  });
}
