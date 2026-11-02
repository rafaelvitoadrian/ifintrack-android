/// screens/pengaturan_screen.dart - Padanan pages/PengaturanPage.jsx (web):
/// host API + test/health, info sesi + JWT, verifikasi token, host DS, host AI,
/// bersihkan data UI.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import '../service/diagnostics.dart';

import '../config.dart';
import '../service/api.dart';
import '../service/access_store.dart';
import '../service/api_error.dart';
import '../service/debug_log.dart';
import '../service/http_client.dart' show httpLog;
import '../service/session_store.dart';
import '../store/app_store.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'debug_log_screen.dart';

class PengaturanScreen extends StatefulWidget {
  final VoidCallback onLogout;
  const PengaturanScreen({super.key, required this.onLogout});

  @override
  State<PengaturanScreen> createState() => _PengaturanScreenState();
}

class _PengaturanScreenState extends State<PengaturanScreen> {
  late TextEditingController _host;
  String? _pingResult;
  bool _pingOk = false;
  String? _healthResult;
  bool _healthDown = false;
  String _busy = '';
  final List<String> _recentLog = [];
  StreamSubscription? _logSubscription;

  @override
  void initState() {
    super.initState();
    _host = TextEditingController(text: SessionStore.instance.host);
    // Log request terbaru (padanan log drawer web, ringkas 10 baris).
    _logSubscription = httpLog.listen((entry) {
      if (!mounted || !diagnosticsAllowed) return;
      setState(() {
        _recentLog.insert(0,
            '${entry.method} ${entry.path} -> ${entry.status} (${entry.ms}ms)');
        if (_recentLog.length > 10)
          _recentLog.removeRange(10, _recentLog.length);
      });
    });
  }

  @override
  void dispose() {
    _logSubscription?.cancel();
    _host.dispose();
    super.dispose();
  }

  Future<void> _saveHost() async {
    await SessionStore.instance.setHost(_host.text);
    _host.text = SessionStore.instance.host;
    _snack('Host disimpan.');
  }

  Future<void> _testPing() async {
    setState(() => _busy = 'ping');
    try {
      final res = await api.ping(
          SessionStore.instance.host, SessionStore.instance.loginMode == 'v2');
      setState(() {
        _pingResult = '${res.note} (${res.ms}ms, HTTP ${res.status})';
        _pingOk = true;
      });
    } on Object catch (e) {
      setState(() {
        _pingResult = '$e';
        _pingOk = false;
      });
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _runHealth() async {
    setState(() => _busy = 'health');
    try {
      final res = await api.health(SessionStore.instance.host);
      final status =
          res.data is Map ? '${(res.data as Map)['status'] ?? '?'}' : '?';
      setState(() {
        _healthDown = res.down;
        _healthResult =
            'Health: HTTP ${res.status} (${res.ms}ms) — status $status. '
            '${res.down ? 'DOWN bisa berarti indikator sekunder (DB/JMS) bermasalah; endpoint lain mungkin tetap jalan.' : 'Semua indikator UP.'}';
      });
    } on Object catch (e) {
      setState(() {
        _healthResult = '$e';
        _healthDown = true;
      });
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _verifyToken() async {
    try {
      final res = await api.whoami();
      final value = (res.text).replaceAll(RegExp(r'<\/?[^>]+>'), '').trim();
      _snack(
          'Token valid. Principal: ${value.isEmpty ? '(principal kosong)' : value}');
    } on ApiError catch (err) {
      if (err.status == 401) {
        _snack('Token tidak valid / kedaluwarsa.', error: true);
        return;
      }
      try {
        final list = await api.listAkun();
        _snack(
            'Token valid. ${list.length} akun terlihat untuk principal ini.');
      } on ApiError catch (err2) {
        if (err2.status == 401) {
          _snack('Token tidak valid / kedaluwarsa.', error: true);
        } else {
          _snack('Verifikasi gagal: ${err2.message}', error: true);
        }
      }
    }
  }

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Keluar'),
        content: const Text(
            'Hapus token dari perangkat dan kembali ke halaman login?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: colorExpense),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Keluar')),
        ],
      ),
    );
    if (ok == true) {
      await SessionStore.instance.clearSession();
      AppStore.instance.invalidate();
      widget.onLogout();
    }
  }

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(safeErrorText(message)),
        backgroundColor: error ? Theme.of(context).colorScheme.error : null));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: AccessStore.instance,
      builder: (context, _) => _buildAuthorized(context));

  Widget _buildAuthorized(BuildContext context) {
    final session = SessionStore.instance;
    final info = session.jwtPayload;
    final expired = session.isLoggedIn && session.isTokenExpired;
    return ListView(padding: const EdgeInsets.all(16), children: [
      const PageHeader(
          title: 'Pengaturan',
          subtitle: 'Host API, sesi login, dan preferensi.'),
      if (diagnosticsAllowed)
        Panel(title: 'Host API', children: [
          TextField(
              controller: _host,
              decoration: InputDecoration(
                  labelText: 'Base URL server',
                  suffixIcon: IconButton(
                      icon: const Icon(Icons.save), onPressed: _saveHost))),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            OutlinedButton(
                onPressed: _busy == 'ping' ? null : _testPing,
                child: Text(
                    _busy == 'ping' ? 'Menguji…' : 'Test koneksi (cepat)')),
            OutlinedButton(
                onPressed: _busy == 'health' ? null : _runHealth,
                child: Text(_busy == 'health'
                    ? 'Memeriksa…'
                    : 'Health check (lambat)')),
          ]),
          if (_pingResult != null)
            Callout(tone: _pingOk ? 'success' : 'error', text: _pingResult!),
          if (_healthResult != null)
            Callout(
                tone: _healthDown ? 'warn' : 'success', text: _healthResult!),
          Callout(tone: 'info', text: kNotes['identityIsEmail']!),
        ]),
      if (diagnosticsAllowed)
        Panel(title: 'Gateway AI', children: [
          KvList(pairs: [
            ('Host API', session.host),
            ('Host AI (server UI)', session.aiHost),
          ]),
          const SizedBox(height: 8),
          Text(
              'Gateway AI terpisah menyimpan kredensial router di server. Mode Mastra tidak digunakan.',
              style: Theme.of(context).textTheme.bodySmall),
        ]),
      Panel(title: 'Tampilan', children: [
        DropdownButtonFormField<String>(
          isExpanded: true,
          value: session.themeMode,
          decoration: const InputDecoration(
            labelText: 'Tema aplikasi',
            prefixIcon: Icon(Icons.palette_outlined, size: 19),
          ),
          borderRadius: BorderRadius.circular(AppRadius.md),
          items: const [
            DropdownMenuItem(
                value: 'light',
                child: Text('Terang — krem & hijau (iFintract)',
                    style: TextStyle(fontSize: 13))),
            DropdownMenuItem(
                value: 'dark',
                child: Text('Gelap — navy & amber',
                    style: TextStyle(fontSize: 13))),
            DropdownMenuItem(
                value: 'system',
                child: Text('Ikuti sistem', style: TextStyle(fontSize: 13))),
          ],
          onChanged: (v) {
            if (v == null) return;
            SessionStore.instance.setThemeMode(v).then((_) {
              if (mounted) setState(() {});
            });
          },
        ),
        Callout(tone: 'info', text: kNotes['themeNote']!),
      ]),
      if (diagnosticsAllowed)
        Panel(title: 'Mode debug', children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: session.debugMode,
            onChanged: (v) {
              SessionStore.instance.setDebugMode(v).then((_) {
                if (mounted) setState(() {});
              });
            },
            title: const Text('Mode debug', style: TextStyle(fontSize: 13.5)),
            subtitle: const Text(
              'Catat semua request/response dan tampilkan respons mentah.',
              style: TextStyle(fontSize: 11.5),
            ),
            secondary: const Icon(Icons.bug_report_outlined, size: 20),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: session.showRawJson,
            onChanged: session.debugMode
                ? (v) {
                    SessionStore.instance.setShowRawJson(v).then((_) {
                      if (mounted) setState(() {});
                    });
                  }
                : null,
            title: const Text('Tampilkan raw JSON',
                style: TextStyle(fontSize: 13.5)),
            subtitle: const Text(
              'Panel JSON pada dialog detail akun, transaksi, kategori, dan user.',
              style: TextStyle(fontSize: 11.5),
            ),
            secondary: const Icon(Icons.data_object_rounded, size: 20),
          ),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const DebugLogScreen()),
              ),
              icon: const Icon(Icons.receipt_long_outlined, size: 17),
              label: Text('Log API (${DebugLog.instance.entries.length})'),
            ),
            OutlinedButton.icon(
              onPressed: () {
                DebugLog.instance.clear();
                setState(() {});
                _snack('Log API dibersihkan.');
              },
              icon: const Icon(Icons.delete_sweep_outlined, size: 17),
              label: const Text('Hapus log'),
            ),
          ]),
          const SizedBox(height: 8),
          Callout(tone: 'warn', text: kNotes['debugNote']!),
        ]),
      if (diagnosticsAllowed)
        Panel(title: 'Sesi', children: [
          KvList(pairs: [
            ('Host', session.host),
            ('Identitas', session.identity.isEmpty ? '—' : session.identity),
            (
              'Endpoint login',
              session.loginMode == 'v2'
                  ? 'v2 — /api/v1/user/loginv2'
                  : 'v1 — /api/v1/user/login'
            ),
            ('Token', session.isLoggedIn ? 'ada' : 'tidak ada'),
            (
              'Penyimpanan',
              session.storageDegraded
                  ? 'cadangan (Keystore perangkat tidak bisa dipakai)'
                  : 'terenkripsi (Android Keystore)'
            ),
            ('Subject (sub)', '${info?['sub'] ?? '—'}'),
            (
              'Login at',
              session.loginAt > 0
                  ? fmtDateTime(
                      DateTime.fromMillisecondsSinceEpoch(session.loginAt))
                  : '—'
            ),
            (
              'Expires at',
              session.expiresAt != null ? fmtDateTime(session.expiresAt) : '—'
            ),
            (
              'Status',
              !session.isLoggedIn
                  ? 'tanpa sesi'
                  : expired
                      ? 'KEDALUWARSA'
                      : 'AKTIF'
            ),
          ]),
          if (session.isLoggedIn) ...[
            const SizedBox(height: 8),
            JsonViewer(value: info),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              OutlinedButton(
                  onPressed: _verifyToken,
                  child: const Text('Verifikasi token (GET /test)')),
              FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: colorExpense),
                  onPressed: _logout,
                  child: const Text('Keluar')),
            ]),
          ],
        ]),
      if (diagnosticsAllowed)
        Panel(title: 'Versi endpoint login', children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            value: session.loginMode,
            decoration:
                const InputDecoration(labelText: 'Versi endpoint login'),
            items: const [
              DropdownMenuItem(
                  value: 'v1', child: Text('v1 — /api/v1/user/login')),
              DropdownMenuItem(
                  value: 'v2', child: Text('v2 — /api/v1/user/loginv2')),
            ],
            onChanged: (v) {
              if (v != null) SessionStore.instance.setLoginMode(v);
            },
          ),
          Callout(tone: 'warn', text: kNotes['loginV2Caveat']!),
        ]),
      if (diagnosticsAllowed)
        Panel(title: 'Log request (10 terakhir)', children: [
          if (_recentLog.isEmpty)
            Text('Belum ada request.',
                style: Theme.of(context).textTheme.bodySmall)
          else
            ..._recentLog.map((l) => Text(l,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11))),
        ]),
      if (!diagnosticsAllowed)
        Panel(title: 'Akun Anda', children: [
          KvList(pairs: [
            ('Email', session.identity),
            ('Sesi', expired ? 'Kedaluwarsa' : 'Aktif')
          ]),
          TextButton(onPressed: _logout, child: const Text('Keluar')),
        ]),
      Panel(title: 'Bersihkan data UI', children: [
        FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: colorExpense),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Bersihkan data UI'),
                  content: const Text(
                      'Hapus semua data UI (host, sesi, preferensi) dari perangkat ini?'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Batal')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Bersihkan')),
                  ],
                ),
              );
              if (ok == true) {
                await SessionStore.instance.clearAllUiData();
                AppStore.instance.invalidate();
                widget.onLogout();
              }
            },
            icon: const Icon(Icons.delete_forever, size: 18),
            label: const Text('Bersihkan semua data UI')),
      ]),
    ]);
  }
}
