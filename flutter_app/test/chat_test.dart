import 'dart:io';
import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:akunkeuangan_mobile/screens/ai_screen.dart';
import 'package:akunkeuangan_mobile/service/session_store.dart';
import 'package:akunkeuangan_mobile/theme.dart';
import 'agent_fixtures.dart';

Future<void> capture(WidgetTester t, String name) async {
  if (!const bool.fromEnvironment('CAPTURE_PREVIEW')) return;
  final boundary = t.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('chat-capture')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/qa/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> tapText(WidgetTester t, String text) async {
  final finder = find.text(text).last;
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t
      .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
  await t.pumpAndSettle();
}

Future<void> send(WidgetTester t, String text) async {
  await t.enterText(find.widgetWithText(TextField, 'Pesan untuk Tebby'), text);
  await t.pump();
  await t.tap(find.byTooltip('Kirim pesan'));
  await t.pumpAndSettle();
  if (find.text('Izinkan analisis keuangan dengan AI?').evaluate().isNotEmpty)
    await tapText(t, 'Izinkan & lanjutkan');
  await t
      .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    mockStorage();
    await (FontLoader('Poppins')
          ..addFont(rootBundle.load('assets/fonts/Poppins-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Poppins-SemiBold.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  Future<void> mount(WidgetTester t, FakeAgent fake, FakeMedia media, Size size,
      {bool dark = false, double scale = 1}) async {
    await t.pumpWidget(const SizedBox());
    t.view.physicalSize = size;
    await t.binding.setSurfaceSize(size);
    await t.runAsync(() async {
      await allowAgent();
      await SessionStore.instance
          .setSession('fixture-$size-$dark-$scale', 'fixture-user');
      await allowAgent();
    });
    await t.pumpWidget(RepaintBoundary(
        key: const ValueKey('chat-capture'),
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: dark ? darkTheme() : lightTheme(),
            builder: (c, child) => MediaQuery(
                data: MediaQuery.of(c).copyWith(
                    textScaler: TextScaler.linear(scale),
                    disableAnimations: true),
                child: child!),
            home: AiScreen(service: fake, media: media))));
    await t.pumpAndSettle();
    await t
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await t.pumpAndSettle();
  }

  testWidgets('chat layout matrix and complete conversation controls',
      (t) async {
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(() => t.binding.setSurfaceSize(null));
    for (final size in [
      const Size(320, 568),
      const Size(390, 844),
      const Size(760, 360),
      const Size(800, 1000)
    ]) {
      for (final dark in [false, true]) {
        for (final scale in [1.0, 2.0]) {
          debugPrint('QA layout: $size dark=$dark scale=$scale');
          await t.pumpWidget(const SizedBox());
          final fake = FakeAgent(), media = FakeMedia();
          await mount(t, fake, media, size, dark: dark, scale: scale);
          expect(t.takeException(), isNull, reason: 'empty $size $dark $scale');
          await send(t, 'Ringkas belanja');
          expect(fake.calls, 1,
              reason: t
                  .widgetList<Text>(find.byType(Text))
                  .map((v) => v.data)
                  .join(' | '));
          expect(find.byTooltip('Hentikan respons'), findsOneWidget);
          expect(t.takeException(), isNull,
              reason: 'stream $size $dark $scale');
          if (size.width == 390 && scale == 1)
            await capture(t, 'agent-stream-${dark ? 'dark' : 'light'}');
          fake.finish();
          await t.pumpAndSettle();
          await t.drag(find.byType(ListView).first, const Offset(0, 1800));
          await t.pumpAndSettle();
          await t.scrollUntilVisible(find.byTooltip('Salin jawaban'), 120,
              scrollable: find.byType(Scrollable).first);
          await t.pumpAndSettle();
          expect(find.byTooltip('Salin jawaban'), findsOneWidget);
          expect(t.takeException(), isNull,
              reason: 'answer $size $dark $scale');
          if (size.width == 390 && scale == 1)
            await capture(t, 'agent-answer-${dark ? 'dark' : 'light'}');
          if (size.width == 760 && scale == 2) {
            t.view.viewInsets = const FakeViewPadding(bottom: 200);
            await t.pumpAndSettle();
            expect(t.takeException(), isNull,
                reason: 'landscape keyboard $dark');
            expect(find.widgetWithText(TextField, 'Pesan untuk Tebby'),
                findsOneWidget);
            t.view.resetViewInsets();
            await t.pumpAndSettle();
            await t.tap(find.byTooltip('Buka daftar chat'));
            await t.pumpAndSettle();
            t.view.viewInsets = const FakeViewPadding(bottom: 200);
            await t.pumpAndSettle();
            await t.ensureVisible(find.widgetWithText(TextField, 'Cari chat'));
            await t.pumpAndSettle();
            expect(t.takeException(), isNull, reason: 'history keyboard $dark');
            t.view.resetViewInsets();
            await t.sendKeyEvent(LogicalKeyboardKey.escape);
            await t.pumpAndSettle();
          }
        }
      }
    }
    await t.pumpWidget(const SizedBox());
    final fake = FakeAgent(), media = FakeMedia();
    await mount(t, fake, media, const Size(390, 844));
    await t.tap(find.text(suggestions.first));
    await t.pumpAndSettle();
    expect(fake.calls, 0);
    await t.tap(find.byTooltip('Kirim pesan'));
    await t.pumpAndSettle();
    if (find.text('Batal').evaluate().isNotEmpty) {
      await tapText(t, 'Batal');
      expect(fake.calls, 0);
      await t.tap(find.byTooltip('Kirim pesan'));
      await t.pumpAndSettle();
      await tapText(t, 'Izinkan & lanjutkan');
    }
    expect(fake.calls, 1,
        reason: t
            .widgetList<Text>(find.byType(Text))
            .map((v) => v.data)
            .join(' | '));
    await t.tap(find.text('Membaca data keuangan…').first);
    await t.pumpAndSettle();
    expect(find.text('Detail proses'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    fake.finish();
    await t.pumpAndSettle();
    await t.ensureVisible(find.byTooltip('Salin jawaban'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Salin jawaban'));
    await t
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await t.pumpAndSettle();
    expect(find.text('Jawaban tersalin.'), findsOneWidget);
    debugPrint('QA: history');
    await t.tap(find.byTooltip('Buka daftar chat'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Cari chat'), 'tidak ada');
    await t.pumpAndSettle();
    expect(find.text('Tidak ada chat yang cocok.'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Cari chat'), 'Belanja');
    await t.pumpAndSettle();
    await tapText(t, 'Belanja bulan ini');
    debugPrint('QA: rename');
    await t.tap(find.byTooltip('Menu chat'));
    await t.pumpAndSettle();
    await tapText(t, 'Ubah nama');
    await t.enterText(find.widgetWithText(TextField, 'Nama chat'), '');
    await tapText(t, 'Simpan nama');
    expect(find.text('Isi nama chat.'), findsOneWidget);
    await t.enterText(
        find.widgetWithText(TextField, 'Nama chat'), 'Keuangan keluarga');
    await tapText(t, 'Simpan nama');
    await t.pump(const Duration(milliseconds: 300));
    await t.pumpAndSettle();
    expect(fake.title, 'Keuangan keluarga');
    await t.tap(find.byTooltip('Menu chat'));
    await t.pumpAndSettle();
    await tapText(t, 'Muat ulang riwayat');
    await t.tap(find.byTooltip('Mode persetujuan'));
    await t.pumpAndSettle();
    await tapText(t, 'Setujui untuk saya');
    await tapText(t, 'Batal');
    expect(fake.mode, 'ask');
    await t.tap(find.byTooltip('Input suara'));
    await t.pumpAndSettle();
    await tapText(t, 'Dikte bahasa Indonesia');
    expect(find.widgetWithText(TextField, 'Pesan untuk Tebby'), findsOneWidget);
    expect(
        t
            .widget<TextField>(
                find.widgetWithText(TextField, 'Pesan untuk Tebby'))
            .controller!
            .text,
        'Ringkas pengeluaran');
    media.pendingPick = Completer();
    await t.tap(find.byTooltip('Lampirkan PDF atau foto'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Batalkan lampiran'));
    await t.pumpAndSettle();
    media.pendingPick!.complete(null);
    await t.pumpAndSettle();
    media.pendingPick = null;
    expect(fake.uploads, 0);
    await t.tap(find.byTooltip('Lampirkan PDF atau foto'));
    await t.pumpAndSettle();
    expect(fake.uploads, 2);
    expect(media.rendered, 1);
    expect(find.textContaining('mutasi.pdf'), findsOneWidget);
    debugPrint('QA: attachments');
    await t.tap(find.byTooltip('Lepas lampiran'));
    await t.pumpAndSettle();
    expect(fake.discarded, 1);
    await t.tap(find.byTooltip('Lampirkan PDF atau foto'));
    await t.pumpAndSettle();
    await send(t, 'Baca lampiran');
    expect(fake.lastUser!.metadata['attachment']['id'], attachmentId);
    await t.tap(find.byTooltip('Hentikan respons'));
    await t.pumpAndSettle();
    expect(find.textContaining('Proses dihentikan.'), findsOneWidget);
    await tapText(t, 'Muat ulang');
    await tapText(t, 'Coba lagi');
    fake.finish();
    await t.pumpAndSettle();
    debugPrint('QA: declined proposal');
    await send(t, 'Catat makan siang');
    fake.finish(withProposal: true);
    await t.pumpAndSettle();
    expect(fake.writes, 0);
    expect(find.text('internal-987'), findsNothing);
    await tapText(t, 'Tolak');
    expect(fake.actionStatus, 'declined');
    expect(fake.writes, 0);
    fake.actionStatus = 'pending';
    await tapText(t, 'Periksa status');
    await send(t, 'Catat makan siang lagi');
    fake.finish(withProposal: true);
    await t.pumpAndSettle();
    debugPrint('QA: manual approval');
    await tapText(t, 'Setujui & simpan');
    expect(fake.writes, 1);
    expect(fake.continuation, 1);
    fake.finish();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Mode persetujuan'));
    await t.pumpAndSettle();
    await tapText(t, 'Setujui untuk saya');
    await tapText(t, 'Gunakan mode');
    expect(fake.mode, 'auto');
    fake.actionStatus = 'pending';
    debugPrint('QA: automatic approval');
    await send(t, 'Catat pemasukan');
    fake.finish(withProposal: true);
    await t.pumpAndSettle();
    expect(fake.writes, 2);
    expect(fake.states.last, 'automatic');
    fake.finish();
    await t.pumpAndSettle();
    debugPrint('QA: new/delete');
    await t.tap(find.byTooltip('Mode persetujuan'));
    await t.pumpAndSettle();
    await tapText(t, 'Akses penuh');
    await tapText(t, 'Gunakan mode');
    expect(fake.mode, 'full');
    await t.tap(find.byTooltip('Mode persetujuan'));
    await t.pumpAndSettle();
    await tapText(t, 'Tanya selalu');
    expect(fake.mode, 'ask');
    await t.tap(find.byTooltip('Chat baru'));
    await t.pumpAndSettle();
    expect(fake.created, 1);
    await t.tap(find.byTooltip('Menu chat'));
    await t.pumpAndSettle();
    await tapText(t, 'Hapus chat');
    await tapText(t, 'Hapus chat');
    expect(fake.deletes, 1);
    FocusManager.instance.primaryFocus?.unfocus();
    var historyFocused = false;
    for (var i = 0; i < 30 && !historyFocused; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      FocusManager.instance.primaryFocus?.context
          ?.visitAncestorElements((element) {
        if (element.widget is IconButton &&
            (element.widget as IconButton).tooltip == 'Buka daftar chat') {
          historyFocused = true;
          return false;
        }
        return true;
      });
    }
    expect(historyFocused, true);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(find.text('Daftar chat'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
