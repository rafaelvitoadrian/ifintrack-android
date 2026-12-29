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
import 'package:akunkeuangan_mobile/service/bank_notification_service.dart';
import 'package:akunkeuangan_mobile/service/http_client.dart';
import 'package:akunkeuangan_mobile/service/report_source.dart';
import 'package:akunkeuangan_mobile/service/session_store.dart';
import 'package:akunkeuangan_mobile/store/app_store.dart';
import 'package:akunkeuangan_mobile/screens/report_screen.dart';
import 'package:akunkeuangan_mobile/screens/report_view.dart';
import 'package:akunkeuangan_mobile/screens/bank_notifications_screen.dart';
import 'package:akunkeuangan_mobile/theme.dart';
import 'package:akunkeuangan_mobile/util/permissions.dart';
import 'package:akunkeuangan_mobile/util/report_model.dart';
import 'package:akunkeuangan_mobile/widgets/bank_notification_coordinator.dart';

class _NoFiles extends PathProviderPlatform {
  @override
  Future<String?> getApplicationSupportPath() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
      'report drilldown, periods and bank review remain responsive with large text',
      (tester) async {
    PathProviderPlatform.instance = _NoFiles();
    FlutterSecureStorage.setMockInitialValues({});
    await tester.runAsync(() async {
      await (FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
          .load();
    });
    final oldClient = httpClient;
    var writes = 0;
    final date = DateTime.now();
    final categories = [
      {'id': 7, 'category_type': 1, 'category_name': 'Gaji'},
      {
        'id': 8,
        'category_type': 2,
        'category_name': 'Belanja kebutuhan keluarga dan transportasi'
      },
    ];
    final transactions = [
      for (var i = 0; i < 35; i++)
        {
          'id': i,
          'name': 'Transaksi pengeluaran keluarga $i',
          'description': 'Keterangan transaksi lengkap',
          'transactionDate': date.toIso8601String(),
          'nominal': 1234567890,
          'jenis': i == 0 ? 1 : 2,
          'category': {'id': i == 0 ? 7 : 8}
        },
    ];
    httpClient = MockClient((request) async {
      if (request.method == 'POST') writes++;
      Object value = [];
      if (request.url.path.endsWith('fetchAuthorizedPermissionProfiles'))
        value = [
          {
            'userRoles': [
              {
                'userRoleFunctions': [
                  for (final name in menuFunctions.values)
                    {
                      'function': {'functionName': name},
                      'accessLevel': {'accessLevelName': 'Approve'}
                    }
                ]
              }
            ]
          }
        ];
      if (request.url.path == '/api/v1/akunkeuangan')
        value = [
          {
            'id': 1,
            'name': 'Rekening keluarga dengan nama panjang',
            'accountNumber': '001'
          }
        ];
      if (request.url.path.contains('category')) value = categories;
      if (request.url.path.contains('transaksikeuangan')) value = transactions;
      return http.Response(jsonEncode(value), 200,
          headers: {'content-type': 'application/json'});
    });
    addTearDown(() => httpClient = oldClient);
    await tester.runAsync(() async {
      await SessionStore.instance.setHost('https://fixture:9091');
      await SessionStore.instance.setSession('fixture-token', 'fixture-user');
      await AccessStore.instance.load();
    });
    AppStore.instance.invalidate();
    await AppStore.instance.load();
    AppStore.instance.setActiveAccount(1);
    final row = <String, dynamic>{
      'id': 'fixture-bank',
      'bank': 'OCTO',
      'amount': 295000,
      'description': 'Purchase with QR, MAS BABO',
      'direction': 'expense',
      'occurredAt': date.millisecondsSinceEpoch,
      'status': 'queued',
      'accountId': '1',
      'categoryId': '8'
    };
    const channel = MethodChannel('ifintrack/bank_notifications');
    Completer<Object?>? pendingList;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async {
      if (call.method == 'status')
        return {
          'supported': true,
          'enabled': true,
          'ownerMatches': true,
          'permissionGranted': true,
          'notificationsGranted': true,
          'connected': true
        };
      if (call.method == 'list')
        return pendingList == null ? [row] : pendingList.future;
      if (call.method == 'update') {
        row.addAll(Map<String, dynamic>.from((call.arguments as Map)['patch']));
        return row;
      }
      return null;
    });
    await BankNotificationService.instance.refresh();
    final capture = GlobalKey();
    Future<void> show(Widget child, bool dark, double scale) async {
      await tester.pumpWidget(RepaintBoundary(
          key: capture,
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: dark ? darkTheme() : lightTheme(),
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!),
              home: Scaffold(body: SafeArea(child: child)))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    Future<void> screenshot(String name) async {
      if (!const bool.fromEnvironment('CAPTURE_PREVIEW')) return;
      await tester.runAsync(() async {
        final boundary =
            capture.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final img = await boundary.toImage(pixelRatio: 2);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        final out = File('build/qa/$name.png');
        await out.parent.create(recursive: true);
        await out.writeAsBytes(bytes!.buffer.asUint8List());
        img.dispose();
      });
    }

    for (final size in [
      const Size(320, 568),
      const Size(360, 800),
      const Size(800, 360)
    ]) {
      await tester.binding.setSurfaceSize(size);
      for (final dark in [false, true]) {
        for (final scale in [1.0, 1.8]) {
          await show(ReportScreen(key: UniqueKey()), dark, scale);
          if (size.width == 360 && scale == 1)
            await screenshot('report-${dark ? 'dark' : 'light'}');
          await tester.tap(find.byIcon(Icons.calendar_month_rounded).first);
          await tester.pumpAndSettle();
          expect(find.text('Kuartalan'), findsOneWidget);
          await tester.ensureVisible(find.text('Tahunan'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Tahunan'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final scroll = find.byType(Scrollable).first;
          await tester.scrollUntilVisible(find.text('Laporan kategori'), 200,
              scrollable: scroll);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          if (size.width == 360 && scale == 1) {
            await tester.drag(scroll, const Offset(0, -350));
            await tester.pumpAndSettle();
            await screenshot('report-categories-${dark ? 'dark' : 'light'}');
          }
          await show(
              ReportDetailScreen(
                  source: LocalReportSource(
                      ReportDataset(transactions, categories)),
                  initialRange: ReportRange(ReportPeriod.month, date),
                  direction: 2,
                  accountName: 'Rekening keluarga',
                  categoryKey: '8',
                  categoryName: '${categories[1]['category_name']}'),
              dark,
              scale);
          await tester.scrollUntilVisible(
              find.text('Transaksi pengeluaran keluarga 9'), 200,
              scrollable: find.byType(Scrollable).first);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await show(
              BankNotificationEditor(
                  key: UniqueKey(), item: BankNotificationItem(Map.from(row))),
              dark,
              scale);
          expect(find.text('Gaji'), findsNothing);
          if (size.width == 360 && scale == 1)
            await screenshot('bank-review-${dark ? 'dark' : 'light'}');
          await tester.scrollUntilVisible(
              find.text('Simpan draf, lanjut nanti'), 180,
              scrollable: find.byType(Scrollable).first);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      }
    }
    expect(writes, 0,
        reason:
            'Review and report interactions must never write financial data');
    const eventChannel = MethodChannel('ifintrack/bank_notification_events');
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(eventChannel, (_) async => null);
    await tester.binding.setSurfaceSize(const Size(360, 800));
    for (final dark in [false, true]) {
      await show(BankNotificationsScreen(key: UniqueKey()), dark, 1);
      expect(find.text('Draf transaksi'), findsOneWidget);
      await screenshot('bank-inbox-${dark ? 'dark' : 'light'}');
    }
    await show(const BankNotificationCoordinator(child: Text('Fixture home')),
        false, 1);
    pendingList = Completer<Object?>();
    row['id'] = 'fixture-second';
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'ifintrack/bank_notification_events',
        const StandardMethodCodec().encodeSuccessEnvelope(
            {'type': 'captured', 'id': 'fixture-second'}),
        (_) {});
    await tester.pump();
    expect(BankNotificationService.instance.loading, isTrue);
    expect(find.byType(BankNotificationEditor), findsNothing);
    pendingList.complete([row]);
    pendingList = null;
    await tester.pumpAndSettle();
    expect(find.byType(BankNotificationEditor), findsOneWidget,
        reason:
            'A capture must open review only after its durable record is loaded');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.binding.setSurfaceSize(null);
  });
}
