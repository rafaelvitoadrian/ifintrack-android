import 'dart:convert';

import 'package:akunkeuangan_mobile/screens/pengaturan_screen.dart';
import 'package:akunkeuangan_mobile/service/access_store.dart';
import 'package:akunkeuangan_mobile/service/api.dart';
import 'package:akunkeuangan_mobile/service/http_client.dart';
import 'package:akunkeuangan_mobile/service/session_store.dart';
import 'package:akunkeuangan_mobile/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final requests = <http.Request>[];
  var changeStatus = 200;

  setUp(() {
    final original = httpClient;
    final permission = requestPermissionCheck;
    requestPermissionCheck = AccessStore.instance.allowsRequest;
    requests.clear();
    changeStatus = 200;
    httpClient = MockClient((request) async {
      requests.add(request);
      if (request.url.path.endsWith('/change-password')) {
        return http.Response('{}', changeStatus,
            headers: {'content-type': 'application/json'});
      }
      return http.Response('{}', 200, headers: {
        'content-type': 'application/json',
        'x-user-id': '42',
      });
    });
    addTearDown(() {
      httpClient = original;
      requestPermissionCheck = permission;
    });
  });

  Future<void> login(WidgetTester tester) => tester.runAsync(
      () => SessionStore.instance.setSession('fixture-token', 'budi'));

  Future<void> openForm(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: lightTheme(),
        home: Scaffold(body: PengaturanScreen(onLogout: () {}))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ganti kata sandi'));
    await tester.pumpAndSettle();
  }

  Future<void> fill(
      WidgetTester tester, String current, String next, String repeat) async {
    final fields = find.byType(TextFormField);
    for (final (i, value) in [current, next, repeat].indexed) {
      await tester.enterText(fields.at(i), value);
    }
    await tester.tap(find.widgetWithText(FilledButton, 'Ganti kata sandi'));
    await tester.pumpAndSettle();
  }

  testWidgets('logout ends the session on the server with the current token',
      (tester) async {
    await login(tester);
    await tester.runAsync(api.logout);
    expect(requests.single.method, 'POST');
    expect(requests.single.url.path, endsWith('/api/v1/user/logout'));
    expect(requests.single.headers.toString(), contains('fixture-token'));
  });

  testWidgets('new password is checked before anything is sent',
      (tester) async {
    await login(tester);
    await openForm(tester);
    await fill(tester, 'kata-sandi-lama', 'pendek', 'lain');
    expect(find.text('Gunakan minimal 12 karakter.'), findsOneWidget);
    expect(find.text('Kata sandi belum sama.'), findsOneWidget);
    expect(requests.where((r) => r.url.path.endsWith('/change-password')),
        isEmpty);
  });

  testWidgets('a wrong current password keeps the form and the session',
      (tester) async {
    changeStatus = 400;
    await login(tester);
    await openForm(tester);
    await fill(
        tester, 'kata-sandi-salah', 'kata-sandi-baru-1', 'kata-sandi-baru-1');
    expect(find.text('Kata sandi saat ini salah.'), findsOneWidget);
    expect(SessionStore.instance.isLoggedIn, isTrue);
  });

  testWidgets('a changed password signs the user out', (tester) async {
    await login(tester);
    await openForm(tester);
    await fill(
        tester, 'kata-sandi-lama', 'kata-sandi-baru-1', 'kata-sandi-baru-1');
    final sent =
        requests.lastWhere((r) => r.url.path.endsWith('/change-password'));
    expect(jsonEncode(sent.url.queryParameters) + sent.body, contains('42'));
    expect(sent.url.toString(), isNot(contains('kata-sandi')));
    expect(SessionStore.instance.isLoggedIn, isFalse);
  });
}
