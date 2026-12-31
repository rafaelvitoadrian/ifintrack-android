library;

import 'dart:async';

import 'package:flutter/material.dart';

import 'app.dart';
import 'features.dart';
import 'service/debug_log.dart';
import 'service/access_store.dart';
import 'service/bank_notification_service.dart';
import 'service/http_client.dart';
import 'widgets/common.dart';
import 'service/session_store.dart';
import 'store/app_store.dart';
import 'theme.dart';
import 'widgets/brand.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Berlangganan log request sedini mungkin supaya request pertama tercatat.
  DebugLog.instance.start();
  // Sesi dibaca di latar belakang: UI tampil lebih dulu (splash ringan),
  // sehingga startup tidak menunggu Keystore Android.
  requestPermissionCheck = AccessStore.instance.allowsRequest;
  onUnauthorized = () {
    SessionStore.instance.clearSession();
    AppStore.instance.invalidate();
    DebugLog.instance.clear();
  };
  runApp(const AkunApp());
}

final _lightTheme = lightTheme();
final _darkTheme = darkTheme();

class AkunApp extends StatelessWidget {
  const AkunApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Tema mengikuti preferensi yang disimpan (Pengaturan -> Tampilan).
    return ListenableBuilder(
      listenable: SessionStore.instance,
      builder: (context, _) {
        final mode = SessionStore.instance.themeMode;
        return MaterialApp(
          title: 'iFintrack',
          debugShowCheckedModeBanner: false,
          theme: _lightTheme,
          darkTheme: _darkTheme,
          themeMode: switch (mode) {
            'dark' => ThemeMode.dark,
            'system' => ThemeMode.system,
            _ => ThemeMode.light,
          },
          builder: (context, child) => AnnotatedRegion(
            value: statusBarOn(Theme.of(context).brightness),
            child: child!,
          ),
          home: const BootGate(),
        );
      },
    );
  }
}

/// Menentukan login vs home + menampilkan toast bila sesi lama kedaluwarsa.
class BootGate extends StatefulWidget {
  const BootGate({super.key});

  @override
  State<BootGate> createState() => _BootGateState();
}

class _BootGateState extends State<BootGate> with WidgetsBindingObserver {
  bool _restored = false;
  Timer? _expiryTimer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initialize();
    _expiryTimer =
        Timer.periodic(const Duration(seconds: 15), (_) => _checkExpiry());
  }

  Future<void> _initialize() async {
    await SessionStore.instance.load();
    _checkExpiry();
    if (bankNotificationsAvailable)
      unawaited(BankNotificationService.instance.start());
    if (SessionStore.instance.isLoggedIn) await AppStore.instance.restore();
    if (mounted) setState(() => _restored = true);
  }

  void _checkExpiry() {
    if (SessionStore.instance.isLoggedIn &&
        SessionStore.instance.isTokenExpired) {
      SessionStore.instance.clearSession();
      AppStore.instance.invalidate();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkExpiry();
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: SessionStore.instance,
      builder: (context, _) {
        final session = SessionStore.instance;
        if (!_restored) return const _BootSplash();
        if (!session.isLoggedIn) return LoginWrapper(onLoggedIn: () {});
        return _AccessGate(key: ValueKey('${session.host}\n${session.token}'));
      });
}

class _AccessGate extends StatefulWidget {
  const _AccessGate({super.key});
  @override
  State<_AccessGate> createState() => _AccessGateState();
}

class _AccessGateState extends State<_AccessGate> {
  late Future<void> _load;
  @override
  void initState() {
    super.initState();
    AppStore.instance.ensureSession();
    _load = AccessStore.instance.load();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
      future: _load,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done)
          return const _BootSplash();
        if (snap.hasError)
          return Scaffold(
              body: SafeArea(
                  child: Center(
                      child: ContentWidth(
                          child: SingleChildScrollView(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ErrorBlock(
                                        error: snap.error!,
                                        onRetry: () => setState(() => _load =
                                            AccessStore.instance.load())),
                                    TextButton(
                                        onPressed: () {
                                          SessionStore.instance.clearSession();
                                          AppStore.instance.invalidate();
                                        },
                                        child: const Text('Kembali ke login')),
                                  ]))))));
        return HomeWrapper(onLogout: () {});
      });
}

/// Splash dalam aplikasi: hanya logo + indikator, tanpa aset gambar.
class _BootSplash extends StatelessWidget {
  const _BootSplash();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const IfinMark(size: 54),
          const SizedBox(height: 14),
          Text(
            'iFintrack',
            style: TextStyle(
              fontFamily: AppTypography.family,
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.6,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ]),
      ),
    );
  }
}
