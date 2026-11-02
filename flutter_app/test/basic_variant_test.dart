import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:akunkeuangan_mobile/service/access_store.dart';
import 'package:akunkeuangan_mobile/service/bank_notification_service.dart';
import 'package:akunkeuangan_mobile/service/http_client.dart';
import 'package:akunkeuangan_mobile/service/session_store.dart';
import 'package:akunkeuangan_mobile/screens/home_screen.dart';
import 'package:akunkeuangan_mobile/screens/bank_notifications_screen.dart';
import 'package:akunkeuangan_mobile/util/permissions.dart';
import 'package:akunkeuangan_mobile/theme.dart';

class _NoFiles extends PathProviderPlatform {
  @override
  Future<String?> getApplicationSupportPath() async => null;
}

void main() {
  testWidgets(
      'basic hides bank capture even with permission and never calls native bridge',
      (tester) async {
    PathProviderPlatform.instance = _NoFiles();
    FlutterSecureStorage.setMockInitialValues({});
    final previous = httpClient;
    addTearDown(() => httpClient = previous);
    httpClient = MockClient((r) async => http.Response(
        jsonEncode(r.url.path.endsWith('fetchAuthorizedPermissionProfiles')
            ? [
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
              ]
            : []),
        200,
        headers: {'content-type': 'application/json'}));
    await tester.runAsync(() async {
      await SessionStore.instance.setSession('fixture-token', 'fixture-user');
      await AccessStore.instance.load();
    });
    expect(AccessStore.instance.can('transaksi', 'initiate'), isTrue);
    expect(canUseBankInbox, isFalse);
    var calls = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('ifintrack/bank_notifications'), (_) async {
      calls++;
      return null;
    });
    await BankNotificationService.instance.start();
    await BankNotificationService.instance.refresh();
    expect(calls, 0);
    await tester.pumpWidget(
        MaterialApp(theme: lightTheme(), home: HomeScreen(onLogout: () {})));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Notifikasi bank'), findsNothing);
    await tester.tap(find.byType(NavigationDestination).last);
    await tester.pumpAndSettle();
    expect(find.text('Notifikasi bank'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  }, skip: appFlavor != 'basic');
}
