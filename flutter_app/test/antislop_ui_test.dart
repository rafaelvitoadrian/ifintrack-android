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
import 'package:akunkeuangan_mobile/screens/login_screen.dart';
import 'package:akunkeuangan_mobile/screens/pengaturan_screen.dart';
import 'package:akunkeuangan_mobile/service/access_store.dart';
import 'package:akunkeuangan_mobile/service/http_client.dart';
import 'package:akunkeuangan_mobile/service/session_store.dart';
import 'package:akunkeuangan_mobile/theme.dart';
import 'package:akunkeuangan_mobile/widgets/common.dart';
import 'package:akunkeuangan_mobile/util/format.dart';

class _NoFiles extends PathProviderPlatform {
  @override
  Future<String?> getApplicationSupportPath() async => null;
}

double contrast(Color a, Color b) {
  final l1 = a.computeLuminance(), l2 = b.computeLuminance();
  return l1 > l2 ? (l1 + .05) / (l2 + .05) : (l2 + .05) / (l1 + .05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    PathProviderPlatform.instance = _NoFiles();
    FlutterSecureStorage.setMockInitialValues({});
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });

  testWidgets('semantic text colors remain readable on both actual surfaces',
      (tester) async {
    for (final theme in [lightTheme(), darkTheme()]) {
      final scheme = theme.colorScheme;
      for (final pair in [
        (scheme.onPrimary, scheme.primary),
        (scheme.onSecondary, scheme.secondary),
        (scheme.onSecondaryContainer, scheme.secondaryContainer),
        (scheme.onError, scheme.error),
      ]) {
        expect(contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5));
      }
      final surfaces = [theme.colorScheme.surface, theme.cardTheme.color!];
      for (final surface in surfaces) {
        expect(contrast(theme.textTheme.bodySmall!.color!, surface),
            greaterThanOrEqualTo(4.5));
      }
      await tester.pumpWidget(MaterialApp(
          theme: theme,
          home: Builder(builder: (context) {
            for (final tone in ['income', 'expense']) {
              final color = toneColor(context, tone);
              for (final surface in surfaces) {
                final tinted = Color.alphaBlend(
                    color.withValues(
                        alpha: theme.brightness == Brightness.dark ? .14 : .09),
                    surface);
                expect(
                    contrast(
                        readableTextColor(context, color, background: tinted),
                        tinted),
                    greaterThanOrEqualTo(4.5));
              }
            }
            for (final color in [
              AppColors.income,
              AppColors.expense,
              AppColors.warn,
              AppColors.blue,
              AppColors.amber
            ]) {
              final bg = Color.alphaBlend(
                  color.withValues(
                      alpha: theme.brightness == Brightness.dark ? .14 : .09),
                  theme.colorScheme.surface);
              expect(
                  contrast(
                      readableTextColor(context, color, background: bg), bg),
                  greaterThanOrEqualTo(4.5));
            }
            return const SizedBox();
          })));
    }
  });

  test('long balances wrap between thousands groups at large text sizes', () {
    final value = fmtMoney(123456789012345, wrap: true);
    for (final scale in [1.0, 2.0]) {
      final painter = TextPainter(
          text: TextSpan(
              text: value,
              style: const TextStyle(
                  fontFamily: AppTypography.family,
                  fontSize: 28,
                  fontWeight: FontWeight.w600)),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.linear(scale))
        ..layout(maxWidth: 248);
      var offset = 0;
      while (offset < value.length) {
        final line = painter.getLineBoundary(TextPosition(offset: offset));
        expect(line.end, greaterThan(offset));
        final text =
            value.substring(line.start, line.end).replaceAll('\u200B', '');
        expect(
            RegExp(r'^(?:Rp)?\d{1,3}(?:\.\d{3})*\.?$').hasMatch(text), isTrue,
            reason: 'A line must retain complete thousands groups: $text');
        offset = line.end;
      }
      painter.dispose();
    }
    expect(value.replaceAll('\u200B', ''), 'Rp123.456.789.012.345');
    expect(fmtMoney(123456789012345), 'Rp123.456.789.012.345');
  });

  testWidgets(
      'login and settings controls reflow, validate and save across phone and tablet',
      (tester) async {
    var logging = true;
    var writes = 0;
    final original = httpClient;
    addTearDown(() => httpClient = original);
    httpClient = MockClient((request) async {
      if (request.method != 'GET') writes++;
      return http.Response(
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
          headers: {'content-type': 'application/json'});
    });
    final boundary = GlobalKey();
    Future<void> show(Widget screen, Size size, bool dark, double scale) async {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(RepaintBoundary(
          key: boundary,
          child: MaterialApp(
              key: UniqueKey(),
              debugShowCheckedModeBanner: false,
              theme: dark ? darkTheme() : lightTheme(),
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!),
              home: Scaffold(body: screen))));
      await tester.pumpAndSettle();
    }

    Future<void> capture(String name) async {
      if (!const bool.fromEnvironment('CAPTURE_PREVIEW')) return;
      await tester.runAsync(() async {
        final render = boundary.currentContext!.findRenderObject()
            as RenderRepaintBoundary;
        final image = await render.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File('build/qa/$name.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    Future<void> press(String label) async {
      final target = find.text(label);
      await tester.scrollUntilVisible(target, 100,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await SessionStore.instance
        .setSession('fixture-token', 'pengguna@example.test');
    await AccessStore.instance.load();
    for (final size in [
      const Size(320, 568),
      const Size(390, 844),
      const Size(800, 360),
      const Size(600, 900),
      const Size(1024, 768)
    ]) {
      for (final dark in [false, true]) {
        for (final scale in [1.0, 2.0]) {
          debugPrint('QA login/settings: $size dark=$dark text=$scale');
          await show(const LoginScreen(), size, dark, scale);
          if (scale == 1) {
            expect(find.text('Masuk').hitTestable(), findsOneWidget);
          }
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          expect(
              tester
                  .widget<EditableText>(find.byType(EditableText).first)
                  .focusNode
                  .hasFocus,
              isTrue);
          await tester.enterText(find.byType(TextField).first, '');
          await tester.ensureVisible(find.byTooltip('Tampilkan kata sandi'));
          await tester.tap(find.byTooltip('Tampilkan kata sandi'));
          await tester.pumpAndSettle();
          expect(find.byTooltip('Sembunyikan kata sandi'), findsOneWidget);
          await tester.ensureVisible(find.text('Masuk').last);
          await tester.tap(find.text('Masuk').last);
          await tester.pumpAndSettle();
          expect(find.text('Isi email atau nama pengguna.'), findsOneWidget);
          expect(tester.takeException(), isNull);
          if (size.width == 320 && scale == 1) {
            await tester.drag(
                find.byType(Scrollable).first, const Offset(0, 1800));
            await tester.pumpAndSettle();
            await capture('audit-login-${dark ? 'dark' : 'light'}');
          }

          await SessionStore.instance.setThemeMode(dark ? 'dark' : 'light');
          await show(PengaturanScreen(onLogout: () {}), size, dark, scale);
          if (size.width == 390 && scale == 1)
            await capture('audit-settings-${dark ? 'dark' : 'light'}');
          if (size.width == 390 && scale == 1) {
            await press('Diagnostik');
            await capture('settings-diagnostics-${dark ? 'dark' : 'light'}');
            await press('Diagnostik');
          }
          await press('Sistem');
          expect(SessionStore.instance.themeMode, 'system');
          await press('Koneksi');
          if (size.width == 390 && scale == 1) {
            await capture('settings-connection-${dark ? 'dark' : 'light'}');
          }
          final input = find.widgetWithText(TextField, 'Alamat Tebby');
          if (size.width == 800) {
            tester.view.viewInsets = const FakeViewPadding(bottom: 160);
            await tester.pumpAndSettle();
          }
          await tester.ensureVisible(input);
          await tester.enterText(input, 'https://router.fixture.test/v1');
          await tester.pumpAndSettle();
          await press('Simpan alamat Tebby');
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
          expect(
              find.text(
                  'Gunakan alamat HTTPS tanpa sandi, jalur, atau parameter.'),
              findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }
    }
    await show(
        PengaturanScreen(onLogout: () {}), const Size(600, 900), false, 1);
    await press('Koneksi');
    await tester.enterText(find.widgetWithText(TextField, 'Alamat Tebby'),
        'https://gateway.fixture.test/');
    await tester.pumpAndSettle();
    await press('Simpan alamat Tebby');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(SessionStore.instance.aiHost, 'https://gateway.fixture.test');
    logging = false;
    await AccessStore.instance.load();
    await tester.pumpAndSettle();
    expect(find.text('Alamat Tebby'), findsNothing);
    expect(find.text('Mode debug'), findsNothing);
    expect(writes, 0);
    await tester.pumpWidget(const SizedBox());
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets(
      'interactive card is keyboard operable with a visible Material ink layer',
      (tester) async {
    var pressed = 0;
    await tester.pumpWidget(MaterialApp(
        theme: lightTheme(),
        home: Scaffold(
            body: AppCard(
          onTap: () => pressed++,
          child: const Text('Buka kategori'),
        ))));
    expect(
        tester
            .widget<Material>(find
                .ancestor(
                    of: find.byType(InkWell), matching: find.byType(Material))
                .first)
            .color,
        isNotNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(pressed, 1);
  });
}
