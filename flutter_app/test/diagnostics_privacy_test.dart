import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:akunkeuangan_mobile/service/access_store.dart';
import 'package:akunkeuangan_mobile/service/diagnostics.dart';
import 'package:akunkeuangan_mobile/service/http_client.dart';
import 'package:akunkeuangan_mobile/service/session_store.dart';
import 'package:akunkeuangan_mobile/theme.dart';
import 'package:akunkeuangan_mobile/widgets/common.dart';

class _NoFiles extends PathProviderPlatform {
  @override
  Future<String?> getApplicationSupportPath() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
      'internal IDs stay hidden while sanitized JSON requires logging permission',
      (tester) async {
    PathProviderPlatform.instance = _NoFiles();
    FlutterSecureStorage.setMockInitialValues({});
    var logging = false;
    final original = httpClient;
    addTearDown(() => httpClient = original);
    httpClient = MockClient((request) async => http.Response(
        jsonEncode([
          {
            'userRoles': [
              {
                'userRoleFunctions': [
                  if (logging)
                    {
                      'function': {'functionName': 'API Logging'},
                      'accessLevel': {'accessLevelName': 'View'}
                    }
                ]
              }
            ]
          }
        ]),
        200,
        headers: {'content-type': 'application/json'}));
    await tester.runAsync(() async {
      await SessionStore.instance.setSession('fixture', 'user');
      await SessionStore.instance.setDebugMode(true);
      await SessionStore.instance.setShowRawJson(true);
      await AccessStore.instance.load();
    });
    await tester.pumpWidget(MaterialApp(
        theme: lightTheme(),
        home: const Scaffold(
          body: Column(children: [
            KvList(pairs: [
              ('Nama', 'Kas'),
              ('ID', 'secret-internal-id'),
              ('identRevision', 'revision-value')
            ]),
            RawJsonSection(force: true, value: {'hidden': 'secret-json'}),
            JsonViewer(value: {'direct': 'secret-direct-json'}),
          ]),
        )));
    expect(diagnosticsAllowed, isFalse);
    expect(find.text('Kas'), findsOneWidget);
    expect(find.text('secret-internal-id'), findsNothing);
    expect(find.textContaining('secret-json'), findsNothing);
    expect(find.textContaining('secret-direct-json'), findsNothing);
    logging = true;
    await tester.runAsync(() => AccessStore.instance.load());
    await tester.pumpAndSettle();
    expect(find.text('secret-internal-id'), findsNothing);
    expect(find.text('revision-value'), findsNothing);
    expect(find.textContaining('secret-json'), findsOneWidget);
    expect(find.textContaining('secret-direct-json'), findsOneWidget);
    logging = false;
    await tester.runAsync(() => AccessStore.instance.load());
    await tester.pumpAndSettle();
    expect(find.text('secret-internal-id'), findsNothing);
    expect(find.textContaining('secret-json'), findsNothing);
    expect(find.textContaining('secret-direct-json'), findsNothing);
    expect(safeErrorText('GET /api/v1/category/912 failed'),
        isNot(contains('912')));
  });
}
