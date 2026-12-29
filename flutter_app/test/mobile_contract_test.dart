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
import 'package:akunkeuangan_mobile/service/api_error.dart';
import 'package:akunkeuangan_mobile/service/http_client.dart';
import 'package:akunkeuangan_mobile/service/payload.dart';
import 'package:akunkeuangan_mobile/service/session_store.dart';
import 'package:akunkeuangan_mobile/service/kv_store.dart';
import 'package:akunkeuangan_mobile/store/app_store.dart';
import 'package:akunkeuangan_mobile/screens/home_screen.dart';
import 'package:akunkeuangan_mobile/theme.dart';
import 'package:akunkeuangan_mobile/util/finance_dto.dart';
import 'package:akunkeuangan_mobile/util/permissions.dart';
import 'package:akunkeuangan_mobile/util/request_cache.dart';
import 'package:akunkeuangan_mobile/widgets/balance_card.dart';

List<Map<String, dynamic>> profiles({String level = 'Approve'}) => [
      {
        'activationStatus': 'Active',
        'userRoles': [
          {
            'activationStatus': 'Active',
            'userRoleFunctions': [
              for (final name in menuFunctions.values)
                {
                  'function': {'functionName': name},
                  'accessLevel': {'accessLevelName': level},
                },
              {'function': null, 'accessLevel': null},
            ],
          }
        ],
      }
    ];

class _NoTestFiles extends PathProviderPlatform {
  @override
  Future<String?> getApplicationSupportPath() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    PathProviderPlatform.instance = _NoTestFiles();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('permission hierarchy matches web; inactive roles cannot grant access',
      () {
    final index = permissionIndex(profiles(level: 'View'));
    expect(canViewRoute(index, 'dashboard'), isTrue);
    expect(hasPermission(index, 'transaksi', 'initiate'), isFalse);
    expect(canViewRoute(index, 'dailyschedule'), isFalse);
    expect(canViewRoute(index, 'audit'), isFalse);
    expect(
        permissionIndex([
          {
            'userRoles': [
              {
                'activationStatus': 'Inactive',
                'userRoleFunctions': [
                  {
                    'function': {'functionName': 'Transaction'},
                    'accessLevel': {'identAccessLevel': 4}
                  }
                ]
              }
            ]
          }
        ]),
        isEmpty);
    expect(hasPermission(permissionIndex(profiles()), 'users', 'initiate'),
        isTrue);
    expect(hasPermission({}, 'users'), isFalse);
  });

  test(
      'nested DTO IDs, lifecycle revisions and assigned profiles survive edits',
      () {
    final account = normalizeAccount({
      'ident': 12,
      'lifecycleEntity': {
        'identRevision': 13,
        'activationType': {'identActivationType': 1}
      }
    });
    expect(account['id'], 12);
    expect(account['identRevision'], 13);
    final payload =
        akunUpdate(account, {'name': 'Kantong', 'activationType': 4});
    expect(payload['lifecycleEntity'], {
      'identEntity': 12,
      'identRevision': 13,
      'activationType': {'identActivationType': 4}
    });
    final user = normalizeUser({
      'ident': 0,
      'password': 'secret',
      'salt': 'salt',
      'lifecycleEntity': {'identEntity': 190, 'identRevision': 191},
      'permissionProfiles': [
        {'identPermissionProfile': 133}
      ]
    });
    expect(user['id'], 190);
    expect(user.containsKey('password'), isFalse);
    final update = userUpdate(user, {'name': 'Android'});
    expect(update['permissionProfiles'], [
      {'identPermissionProfile': 133}
    ]);
    expect(update.containsKey('password'), isFalse);
    expect(() => userUpdate({'id': 1, 'permissionProfilesLoaded': false}, {}),
        throwsStateError);
  });

  test('serialized storage keeps snapshots current after writes and deletes',
      () async {
    final store = KvStore.instance;
    await Future.wait([store.write('qa.a', '1'), store.write('qa.b', '2')]);
    expect((await store.readAll())['qa.a'], '1');
    expect((await store.readAll())['qa.b'], '2');
    await store.delete('qa.a');
    expect((await store.readAll()).containsKey('qa.a'), isFalse);
    expect((await store.readAll())['qa.b'], '2');
    await store.delete('qa.b');
  });

  test(
      'single-flight reads deduplicate and invalidation rejects old cache fills',
      () async {
    final cache = RequestCache<int>(capacity: 2);
    final old = Completer<int>();
    var calls = 0;
    final a = cache.load('1', () {
      calls++;
      return old.future;
    });
    final b = cache.load('1', () async {
      calls++;
      return 99;
    });
    expect(identical(a, b), isTrue);
    expect(calls, 1);
    cache.invalidate('1');
    await cache.load('1', () async => 2);
    old.complete(1);
    await a;
    expect(cache.peek('1'), 2);
    await cache.load('2', () async => 3);
    await cache.load('3', () async => 4);
    expect(cache.peek('1'), isNull);
  });

  test('writes are denied before network and UTF-8 response text is preserved',
      () async {
    final original = httpClient;
    var calls = 0;
    httpClient = MockClient((req) async {
      calls++;
      return http.Response.bytes(utf8.encode('{"name":"Kopi ☕ • café"}'), 200,
          headers: {'content-type': 'application/json'});
    });
    requestPermissionCheck = (_, __, ___) => false;
    try {
      await expectLater(post('/api/v1/category', const RequestOpts(json: {})),
          throwsA(isA<ApiError>()));
      for (final host in ['http://server.test', 'https://another.test']) {
        await expectLater(get('/read', RequestOpts(host: host)),
            throwsA(isA<ApiError>()));
      }
      expect(calls, 0);
      expect((await get('/read')).data, {'name': 'Kopi ☕ • café'});
      expect(
          redactLogValue({
            'token': 'x',
            'users': [
              {'salt': 'y'}
            ]
          }),
          {
            'token': '[redacted]',
            'users': [
              {'salt': '[redacted]'}
            ]
          });
    } finally {
      httpClient = original;
      requestPermissionCheck = null;
    }
  });

  testWidgets(
      'mobile layout matrix: all sizes, themes, enlarged text and visited tabs',
      (tester) async {
    final originalError = FlutterError.onError;
    FlutterError.onError = (details) {
      debugPrint(details.toString());
      originalError?.call(details);
    };
    addTearDown(() {
      FlutterError.onError = originalError;
    });
    for (final size in const [
      Size(320, 568),
      Size(360, 800),
      Size(412, 915),
      Size(800, 360),
      Size(600, 900),
      Size(1024, 768)
    ]) {
      debugPrint('QA layout size: $size');
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => tester.pumpWidget(const SizedBox()));
      final original = httpClient;
      final calls = <String, int>{};
      httpClient = MockClient((req) async {
        final path = req.url.path;
        calls[path] = (calls[path] ?? 0) + 1;
        Object response = [];
        if (path.endsWith('fetchAuthorizedPermissionProfiles'))
          response = profiles();
        if (path == '/api/v1/akunkeuangan')
          response = [
            {
              'ident': 1,
              'name': 'Kantong tabungan keluarga dengan nama panjang',
              'saldo': 123456789012345,
              'accountNumber': 'AKN01000000000000000000000000001',
              'identActivationType': 1
            }
          ];
        if (path.endsWith('/lists') && path.contains('transaksikeuangan'))
          response = [
            for (var i = 0; i < 30; i++)
              {
                'ident': i + 1,
                'name': 'Transaksi keluarga $i',
                'jenis': i.isEven ? 1 : 2,
                'nominal': 1234567890,
                'transactionDate': '2026-10-23T10:00:00'
              }
          ];
        return http.Response(jsonEncode(response), 200,
            headers: {'content-type': 'application/json'});
      });
      addTearDown(() {
        httpClient = original;
      });
      if (size.width == 320) {
        await tester.runAsync(() async {
          await SessionStore.instance.setHost('https://127.0.0.1:9090');
          await SessionStore.instance.setSession('test-token', 'test');
          await AccessStore.instance.load();
        });
      }
      for (final dark in [false, true]) {
        for (final scale in [1.0, 2.0]) {
          debugPrint('QA theme=$dark text=$scale');
          AppStore.instance.invalidate();
          await AppStore.instance.load();
          AppStore.instance.setActiveAccount(1);
          await tester.pumpWidget(MaterialApp(
              theme: dark ? darkTheme() : lightTheme(),
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!),
              home: RepaintBoundary(
                  key: const ValueKey('capture'),
                  child: HomeScreen(
                      key: ValueKey('$dark:$scale'), onLogout: () {}))));
          await tester.pumpAndSettle();
          debugPrint('QA home rendered');
          expect(tester.takeException(), isNull);
          if (const bool.fromEnvironment('CAPTURE_PREVIEW') &&
              size.width == 360 &&
              scale == 1.0) {
            final boundary = tester.renderObject<RenderRepaintBoundary>(
                find.byKey(const ValueKey('capture')));
            await tester.runAsync(() async {
              final image = await boundary
                  .toImage(pixelRatio: 2)
                  .timeout(const Duration(seconds: 12));
              final bytes =
                  await image.toByteData(format: ui.ImageByteFormat.png);
              final output =
                  File('build/qa/dashboard-${dark ? 'dark' : 'light'}.png');
              await output.parent.create(recursive: true);
              await output.writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          final card = tester.getSize(find.byType(BalanceCard));
          expect(card.width,
              greaterThanOrEqualTo(size.width > 720 ? 688 : size.width - 32));
          for (var tab = 1; tab < 5; tab++) {
            debugPrint('QA tab=$tab');
            await tester.tap(size.width >= 840
                ? find
                    .descendant(
                      of: find.byType(NavigationRail),
                      matching: find.byType(Icon),
                    )
                    .at(tab)
                : find.byType(NavigationDestination).at(tab));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull,
                reason: 'tab $tab, scale $scale, dark $dark');
            if (tab == 1) {
              if (find.text('Seimbang').evaluate().isEmpty) {
                await tester.scrollUntilVisible(find.text('Seimbang'), 240,
                    scrollable: find.byType(Scrollable).first, maxScrolls: 12);
                await tester.pumpAndSettle();
              }
              expect(find.text('Seimbang'), findsOneWidget);
              expect(find.text('Surplus'), findsNothing);
            }
            if (const bool.fromEnvironment('CAPTURE_PREVIEW') &&
                size.width == 360 &&
                scale == 1.0 &&
                [1, 2, 4].contains(tab)) {
              final boundary = tester.renderObject<RenderRepaintBoundary>(
                  find.byKey(const ValueKey('capture')));
              await tester.runAsync(() async {
                final image = await boundary.toImage(pixelRatio: 2);
                final bytes =
                    await image.toByteData(format: ui.ImageByteFormat.png);
                final file =
                    File('build/qa/tab-$tab-${dark ? 'dark' : 'light'}.png');
                await file.parent.create(recursive: true);
                await file.writeAsBytes(bytes!.buffer.asUint8List());
                image.dispose();
              });
            }
          }
          if (size.width == 320 && scale == 2.0) {
            for (final label in ['Kategori', 'Pengguna', 'Pengaturan']) {
              debugPrint('QA opening menu $label');
              await tester.ensureVisible(find.text(label).first);
              await tester.pumpAndSettle();
              await tester.tap(find.text(label).first);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull,
                  reason: '$label at large text');
              await tester.fling(
                  find.byType(Scrollable).last, const Offset(0, -1800), 1600);
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull,
                  reason: '$label lower content');
              await tester.tap(find.byType(BackButton).first);
              await tester.pumpAndSettle();
            }
          }
          expect(find.text('Daily Schedule'), findsNothing);
          expect(find.textContaining('Audit'), findsNothing);
          expect(find.text('Integrasi'), findsNothing);
          final before = Map<String, int>.from(calls);
          await tester.tap(size.width >= 840
              ? find
                  .descendant(
                    of: find.byType(NavigationRail),
                    matching: find.byType(Icon),
                  )
                  .first
              : find.byType(NavigationDestination).first);
          await tester.pumpAndSettle();
          expect(calls, before,
              reason: 'Returning to a visited tab must reuse its state');
          final revision = AppStore.instance.dataRevision;
          AppStore.instance.refresh();
          expect(AppStore.instance.dataRevision, revision + 1);
          expect(AppStore.instance.activeAccountId, 1);
        }
      }
      await tester.pumpWidget(const SizedBox());
    }
  });
}
