import 'dart:async' show unawaited;

import 'package:flutter/material.dart';

import '../config.dart';
import '../service/access_store.dart';
import '../service/api.dart';
import '../service/api_error.dart';
import '../service/debug_log.dart';
import '../service/diagnostics.dart';
import '../service/session_store.dart';
import '../store/app_store.dart';
import '../theme.dart';
import '../util/format.dart';
import '../widgets/app_sheet.dart';
import '../widgets/common.dart';
import 'debug_log_screen.dart';

class PengaturanScreen extends StatelessWidget {
  /// Membuka konfirmasi keluar yang sama dengan tab Lainnya.
  final VoidCallback onLogout;
  const PengaturanScreen({super.key, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    final session = SessionStore.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([session, AccessStore.instance]),
      builder: (context, _) {
        final theme = Theme.of(context);
        final expiry = session.expiresAt;
        final muted = theme.colorScheme.onSurfaceVariant;
        return ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: kScreenPadding,
          children: [
            const PageHeader(title: 'Pengaturan'),
            RowGroup(children: [
              AppRow(
                  leading: Icon(Icons.person_outline_rounded, color: muted),
                  title:
                      session.identity.isEmpty ? 'Akun Anda' : session.identity,
                  subtitle: !session.isLoggedIn || expiry == null
                      ? null
                      : session.isTokenExpired
                          ? 'Sesi kedaluwarsa'
                          : 'Sesi hingga ${fmtDateTime(expiry)}',
                  below:
                      session.storageDegraded || !session.storage.secureUsable
                          ? const _FeedbackText(
                              'Aplikasi memakai penyimpanan cadangan untuk pengaturan. Anda mungkin perlu masuk kembali saat membuka aplikasi.',
                              failed: true,
                            )
                          : null),
              AppRow(
                  leading: Icon(Icons.lock_outline_rounded, color: muted),
                  title: 'Ganti kata sandi',
                  trailing: Padding(
                      padding: const EdgeInsets.only(right: AppSpace.sm),
                      child: Icon(Icons.chevron_right_rounded, color: muted)),
                  onTap: () => changePassword(context))
            ]),
            const SizedBox(height: AppSpace.lg),
            Panel(
                title: 'Tema aplikasi',
                child: _ThemePicker(mode: session.themeMode)),
            if (diagnosticsAllowed)
              _AdvancedSettings(
                  debug: session.debugMode, json: session.showRawJson),
            RowGroup(children: [
              AppRow(
                leading: Icon(Icons.restart_alt_rounded, color: muted),
                title: 'Atur ulang pengaturan',
                subtitle: 'Tema dan koneksi kembali ke setelan awal',
                onTap: () => _reset(context),
              ),
              AppRow(
                leading: Icon(Icons.logout_rounded, color: muted),
                title: 'Keluar',
                onTap: onLogout,
              ),
            ]),
          ],
        );
      },
    );
  }

  Future<void> _reset(BuildContext context) async {
    final session = SessionStore.instance;
    final token = session.token;
    final confirmed = await _confirm(
        context,
        'Atur ulang pengaturan?',
        'Anda akan keluar. Tema dan alamat layanan akan kembali ke setelan awal. '
            'Log di perangkat akan dibersihkan. Transaksi dan kantong tetap tersimpan di server.',
        'Atur ulang');
    if (!confirmed || !context.mounted || session.token != token) return;
    unawaited(api.logout());
    await session.clearAllUiData();
    AppStore.instance.invalidate();
    DebugLog.instance.clear();
  }
}

/// Server mengakhiri semua sesi setelah kata sandi berganti, jadi pengguna
/// masuk lagi dengan kata sandi barunya.
Future<void> changePassword(BuildContext context) async {
  final session = SessionStore.instance;
  final token = session.token;
  final current = TextEditingController();
  final next = TextEditingController();
  final repeat = TextEditingController();
  final messenger = ScaffoldMessenger.of(context);
  final changed = await showFormSheet(context,
      title: 'Ganti kata sandi',
      note: 'Setelah diganti, Anda perlu masuk lagi di semua perangkat.',
      submitLabel: 'Ganti kata sandi',
      children: [
        PasswordField(controller: current, label: 'Kata sandi saat ini'),
        PasswordField(
            controller: next,
            label: 'Kata sandi baru',
            isNew: true,
            validator: (value) => value == current.text
                ? 'Gunakan kata sandi yang berbeda.'
                : null),
        PasswordField(
            controller: repeat,
            label: 'Ulangi kata sandi baru',
            validator: (value) =>
                value == next.text ? null : 'Kata sandi belum sama.')
      ], onSubmit: () async {
    await api.changeOwnPassword(current.text, next.text);
    return true;
  });
  if (!changed) return;
  messenger.showSnackBar(const SnackBar(
      content: Text('Kata sandi diganti. Masuk dengan kata sandi baru.')));
  if (session.token != token) return;
  await session.clearSession();
  AppStore.instance.invalidate();
  DebugLog.instance.clear();
}

Future<bool> _confirm(
    BuildContext context, String title, String message, String action) async {
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Batal')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(action)),
          ],
        ),
      ) ??
      false;
}

class _ThemePicker extends StatelessWidget {
  final String mode;
  const _ThemePicker({required this.mode});

  @override
  Widget build(BuildContext context) {
    final session = SessionStore.instance;
    final scheme = Theme.of(context).colorScheme;
    final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1, 2);
    return LayoutBuilder(builder: (context, box) {
      final stack = scale > 1.3 || box.maxWidth < 280 * scale;
      return AdaptiveTiles(
        minWidth: stack ? box.maxWidth : 90,
        children: [
          for (final (value, label, icon) in const [
            ('light', 'Terang', Icons.light_mode_outlined),
            ('dark', 'Gelap', Icons.dark_mode_outlined),
            ('system', 'Sistem', Icons.brightness_auto_outlined),
          ])
            Builder(builder: (context) {
              final active = mode == value;
              final ink = active ? scheme.onPrimary : scheme.onSurface;
              final symbol = Icon(icon, color: ink);
              final caption = Text(label,
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(color: ink));
              final check =
                  Icon(Icons.check_rounded, size: AppSpace.lg, color: ink);
              return Semantics(
                selected: active,
                inMutuallyExclusiveGroup: true,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: active ? scheme.primary : null,
                    foregroundColor: ink,
                    side: BorderSide(
                        color: active ? scheme.primary : scheme.outlineVariant),
                    padding: const EdgeInsets.all(AppSpace.md),
                  ),
                  onPressed: () => session.setThemeMode(value),
                  child: stack
                      ? Row(children: [
                          symbol,
                          const SizedBox(width: AppSpace.md),
                          Expanded(child: caption),
                          if (active) check,
                        ])
                      : Column(children: [
                          Stack(alignment: Alignment.center, children: [
                            Center(child: symbol),
                            if (active)
                              Align(
                                  alignment: Alignment.centerRight,
                                  child: check),
                          ]),
                          const SizedBox(height: AppSpace.sm),
                          caption,
                        ]),
                ),
              );
            }),
        ],
      );
    });
  }
}

/// Disposing this subtree also discards address drafts and pending results
/// when API Logging permission is revoked.
class _AdvancedSettings extends StatelessWidget {
  final bool debug, json;
  const _AdvancedSettings({required this.debug, required this.json});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.lg),
      child: AppCard(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
        child: Column(children: [
          _Section(
            icon: Icons.dns_outlined,
            title: 'Koneksi',
            subtitle: 'Server iFintrack dan Tebby',
            child: const Column(children: [
              _AddressEditor(tebby: false),
              Divider(height: AppSpace.xxl),
              _AddressEditor(tebby: true),
            ]),
          ),
          const Divider(indent: AppSpace.lg, endIndent: AppSpace.lg),
          _Section(
            icon: Icons.troubleshoot_rounded,
            title: 'Diagnostik',
            subtitle: debug ? 'Pencatatan aktif' : 'Pencatatan nonaktif',
            child: _Diagnostics(debug: debug, json: json),
          ),
        ]),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;
  const _Section(
      {required this.icon,
      required this.title,
      required this.subtitle,
      required this.child});

  @override
  Widget build(BuildContext context) => ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: AppSpace.lg),
        leading: Icon(icon),
        title: Text(title, style: Theme.of(context).textTheme.titleSmall),
        subtitle: Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
        shape: const Border(),
        collapsedShape: const Border(),
        childrenPadding: const EdgeInsets.fromLTRB(
            AppSpace.lg, AppSpace.md, AppSpace.lg, AppSpace.lg),
        children: [child],
      );
}

class _AddressEditor extends StatefulWidget {
  final bool tebby;
  const _AddressEditor({required this.tebby});

  @override
  State<_AddressEditor> createState() => _AddressEditorState();
}

class _AddressEditorState extends State<_AddressEditor> {
  final _session = SessionStore.instance;
  String get _saved => widget.tebby ? _session.aiHost : _session.host;
  String get _default => widget.tebby ? Cfg.defaultAiHost : Cfg.defaultHost;
  late final _field = TextEditingController(
    text: SessionStore.httpsOrigin(_saved) ?? '',
  );
  bool _busy = false;
  String? _error;
  String? _result;
  bool _failed = false;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _edited() => setState(() {
        _error = null;
        _result = null;
      });

  String? _validate() {
    final origin = SessionStore.httpsOrigin(_field.text);
    if (origin == null) {
      setState(() =>
          _error = 'Gunakan alamat HTTPS tanpa sandi, jalur, atau parameter.');
    }
    return origin;
  }

  Future<void> _ping() async {
    if (_busy || !diagnosticsAllowed) return;
    final origin = _validate();
    if (origin == null) return;
    setState(() {
      _busy = true;
      _result = null;
    });
    try {
      final response = await api.ping(origin, true);
      if (!mounted || !diagnosticsAllowed) return;
      _failed = response.status >= 500 || response.status == 404;
      _result = _failed
          ? 'Layanan masuk belum tersedia (HTTP ${response.status}).'
          : 'Server merespons dalam ${response.ms} ms (HTTP ${response.status}).';
    } catch (_) {
      _failed = true;
      _result = 'Server tidak terjangkau. Periksa alamat dan koneksi internet.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save({bool disable = false}) async {
    if (_busy || !diagnosticsAllowed) return;
    final next = disable ? '' : _validate();
    if (next == null) return;
    if (next == _saved) {
      _field.text = next;
      _edited();
      return;
    }
    FocusScope.of(context).unfocus();
    final token = _session.token;
    final confirmed = await _confirm(
        context,
        disable
            ? 'Nonaktifkan Tebby?'
            : widget.tebby
                ? 'Ubah layanan Tebby?'
                : 'Ganti server iFintrack?',
        disable
            ? 'Chat tidak tersedia sampai Anda mengatur kembali alamat layanan Tebby.'
            : widget.tebby
                ? 'Saat Anda mengobrol, aplikasi akan mengirim pesan dan token sesi ke $next. Lanjutkan hanya jika Anda memercayai server ini.'
                : 'Anda akan keluar dan perlu masuk kembali di $next.',
        disable
            ? 'Nonaktifkan'
            : widget.tebby
                ? 'Simpan'
                : 'Ganti dan keluar');
    if (!mounted ||
        !confirmed ||
        !diagnosticsAllowed ||
        token != _session.token) return;
    setState(() => _busy = true);
    try {
      if (widget.tebby) {
        await _session.setAiHost(next);
        if (!mounted) return;
        _field.text = _saved;
        _edited();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                disable ? 'Tebby dinonaktifkan.' : 'Alamat Tebby disimpan.')));
      } else {
        await _session.setHost(next);
        AppStore.instance.invalidate();
        DebugLog.instance.clear();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.tebby ? 'Alamat Tebby' : 'Alamat server';
    final saved = SessionStore.httpsOrigin(_saved);
    final changed = _field.text.trim() != (saved ?? '');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: _field,
        enabled: !_busy,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.url,
        maxLines: 3,
        minLines: 1,
        textInputAction: TextInputAction.done,
        onChanged: (_) => _edited(),
        decoration: InputDecoration(
          labelText: label,
          errorText: _error,
          errorMaxLines: 5,
          hintText: 'https://',
        ),
      ),
      if (_saved.isEmpty || saved == null) ...[
        const SizedBox(height: AppSpace.sm),
        Text(
            _saved.isEmpty && widget.tebby
                ? 'Tebby dinonaktifkan.'
                : 'Periksa kembali alamat tersimpan.',
            style: Theme.of(context).textTheme.bodySmall),
      ],
      if (_result != null) _FeedbackText(_result!, failed: _failed),
      Wrap(spacing: AppSpace.sm, children: [
        if (!widget.tebby)
          TextButton(
            onPressed: _busy ? null : _ping,
            child: Text(_busy ? 'Menguji…' : 'Uji koneksi'),
          ),
        if (_field.text != _default)
          TextButton(
            onPressed: _busy
                ? null
                : () {
                    _field.text = _default;
                    _edited();
                  },
            child: const Text('Gunakan bawaan'),
          ),
        if (widget.tebby && _saved.isNotEmpty)
          TextButton(
              onPressed: _busy ? null : () => _save(disable: true),
              child: const Text('Nonaktifkan Tebby')),
      ]),
      if (changed)
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(
              widget.tebby ? 'Simpan alamat Tebby' : 'Simpan alamat server'),
        ),
    ]);
  }
}

class _FeedbackText extends StatelessWidget {
  final String message;
  final bool failed;
  const _FeedbackText(this.message, {required this.failed});
  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
          child: Text(message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: failed ? Theme.of(context).colorScheme.error : null)),
        ),
      );
}

class _Diagnostics extends StatefulWidget {
  final bool debug, json;
  const _Diagnostics({required this.debug, required this.json});
  @override
  State<_Diagnostics> createState() => _DiagnosticsState();
}

class _DiagnosticsState extends State<_Diagnostics> {
  bool _busy = false;
  String? _message;
  bool _failed = false;

  Future<void> _check({required bool health}) async {
    if (_busy || !diagnosticsAllowed) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final session = SessionStore.instance;
    final token = session.token;
    try {
      if (health) {
        final result = await api.health(session.host);
        final data = result.data;
        _failed = result.down || data is! Map || data['status'] != 'UP';
        _message = _failed
            ? data is Map && data['status'] == 'DOWN'
                ? 'Layanan sedang bermasalah. Coba lagi nanti.'
                : 'Status layanan belum dapat dipastikan.'
            : 'Layanan aktif. Waktu respons ${result.ms} ms.';
      } else {
        await api.whoami();
        _failed = false;
        _message = 'Sesi masih aktif.';
      }
    } catch (error) {
      _failed = true;
      _message = error is ApiError && error.status == 401
          ? 'Sesi kedaluwarsa. Silakan masuk kembali.'
          : 'Pemeriksaan gagal. Coba lagi nanti.';
    } finally {
      if (mounted)
        setState(() {
          _busy = false;
          if (!diagnosticsAllowed || token != session.token) _message = null;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionStore.instance;
    final log = DebugLog.instance;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
        OutlinedButton(
            onPressed: _busy ? null : () => _check(health: false),
            child: const Text('Periksa sesi')),
        OutlinedButton(
            onPressed: _busy ? null : () => _check(health: true),
            child: const Text('Periksa layanan')),
      ]),
      if (_busy || _message != null)
        _FeedbackText(_busy ? 'Memeriksa…' : _message!,
            failed: !_busy && _failed),
      const SizedBox(height: AppSpace.md),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: widget.debug,
        title: const Text('Mode debug'),
        subtitle: const Text(
            'Log dapat memuat nomor rekening dan nominal. Mematikan mode ini akan menghapus log.'),
        onChanged: (enabled) {
          if (!diagnosticsAllowed) return;
          session.setDebugMode(enabled);
        },
      ),
      if (widget.debug) ...[
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: widget.json,
          title: const Text('Tampilkan JSON'),
          subtitle:
              const Text('Lihat data yang sudah disaring pada halaman detail.'),
          onChanged: session.setShowRawJson,
        ),
        ListenableBuilder(
          listenable: log,
          builder: (context, _) => Wrap(spacing: AppSpace.sm, children: [
            TextButton(
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const DebugLogScreen())),
                child: Text('Log API (${log.entries.length})')),
            if (!log.isEmpty)
              TextButton(
                onPressed: log.clear,
                child: const Text('Hapus log'),
              ),
          ]),
        ),
      ],
    ]);
  }
}
