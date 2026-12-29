/// Full-screen iFintrack login, with optional connection settings and v2 auth.
library;

import 'package:flutter/material.dart';

import '../service/api.dart';
import '../service/api_error.dart';
import '../service/diagnostics.dart';
import '../service/session_store.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/common.dart';

class LoginScreen extends StatefulWidget {
  final VoidCallback? onSuccess;
  const LoginScreen({super.key, this.onSuccess});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _session = SessionStore.instance;
  late final TextEditingController _host;
  late final TextEditingController _identity;
  final _password = TextEditingController();

  bool _showPassword = false;
  String _pingText = '';
  Color? _pingColor;
  bool _pinging = false;
  String _error = '';
  final List<String> _hints = [];
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _host = TextEditingController(text: _session.host);
    _identity = TextEditingController(text: _session.identity);
  }

  @override
  void dispose() {
    _host.dispose();
    _identity.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _doPing() async {
    if (_pinging) return;
    final raw = _host.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _pingText = 'Isi alamat server dulu.';
        _pingColor = AppColors.expense;
      });
      return;
    }
    final host = SessionStore.httpsOrigin(raw);
    if (host == null) {
      setState(() {
        _pingText = 'Gunakan alamat HTTPS tanpa jalur atau parameter.';
        _pingColor = AppColors.expense;
      });
      return;
    }
    setState(() {
      _pinging = true;
      _pingText = 'Menguji koneksi...';
      _pingColor = null;
    });
    final started = DateTime.now();
    try {
      final res = await api.ping(host, true);
      if (!mounted) return;
      setState(() {
        _pingText = '${res.note} (${res.ms}ms)';
        _pingColor = AppColors.income;
      });
    } on Object catch (e) {
      if (!mounted) return;
      final took = DateTime.now().difference(started).inMilliseconds;
      setState(() {
        _pingText = safeErrorText(e);
        _pingColor = took > 9000 ? AppColors.warn : AppColors.expense;
      });
    } finally {
      if (mounted) setState(() => _pinging = false);
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _error = '';
      _hints.clear();
    });
    final rawHost = _host.text.trim();
    if (rawHost.isEmpty) {
      setState(() => _error = 'Isi alamat server.');
      return;
    }
    final host = SessionStore.httpsOrigin(rawHost);
    if (host == null) {
      setState(() => _error = 'Gunakan alamat server HTTPS yang valid.');
      return;
    }
    if (_identity.text.trim().isEmpty) {
      setState(() => _error = 'Isi email atau nama pengguna.');
      return;
    }
    if (_password.text.isEmpty) {
      setState(() => _error = 'Isi kata sandi.');
      return;
    }

    final identity = _identity.text.trim();
    final useV2 = true;
    setState(() => _submitting = true);
    try {
      await _session.setHost(host);
      await _session.setIdentity(identity);
      await _session.setLoginMode('v2');
      if (!mounted) return;
      _host.text = host;
      final result = await api.login(host, identity, _password.text, useV2);
      await _session.setSession(result.token, identity);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Login berhasil. Selamat datang.')),
      );
      widget.onSuccess?.call();
    } on ApiError catch (err) {
      if (!mounted) return;
      final hints = <String>[];
      if (useV2 && err.status == 500) {
        hints.add('Layanan masuk sedang bermasalah. Coba lagi beberapa saat.');
      }
      if (err.isNetwork) {
        hints.add(
            'Periksa koneksi internet dan alamat server pada pengaturan koneksi.');
      }
      setState(() {
        _error = safeErrorText(err.message);
        _hints
          ..clear()
          ..addAll(hints);
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height < 700 ||
        MediaQuery.textScalerOf(context).scale(1) > 1.3 ||
        MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      body: DecoratedBox(
        key: const ValueKey('login-background'),
        decoration: BoxDecoration(
            gradient: isDarkMode(context) ? kHeroDarkGradient : kBrandGradient),
        child: Stack(fit: StackFit.expand, children: [
          const Positioned.fill(
              child: IgnorePointer(
                  child: CustomPaint(painter: BalanceBackdrop()))),
          SafeArea(
              child: Center(
            child: LayoutBuilder(
                builder: (context, bounds) => SingleChildScrollView(
                      padding: EdgeInsets.only(
                          bottom: MediaQuery.viewPaddingOf(context).bottom),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                            maxWidth: 540, minHeight: bounds.maxHeight),
                        child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(AppSpace.xl),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      IfinWordmark(
                                          light: true,
                                          markSize: compact ? 40 : 54),
                                      if (!compact) ...[
                                        const SizedBox(height: AppSpace.xl),
                                        Text(
                                            'Catat transaksi dan pantau saldo tiap kantong.',
                                            style: Theme.of(context)
                                                .textTheme
                                                .headlineMedium
                                                ?.copyWith(
                                                    color: Colors.white)),
                                      ],
                                    ]),
                              ),
                              AppCard(
                                radius: AppRadius.xl,
                                color: isDarkMode(context)
                                    ? AppColors.cardDark
                                    : AppColors.bgLight,
                                padding:
                                    const EdgeInsets.fromLTRB(24, 28, 24, 24),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text('Masuk ke akun',
                                          style: Theme.of(context)
                                              .textTheme
                                              .headlineSmall),
                                      const SizedBox(height: 16),
                                      TextField(
                                        controller: _identity,
                                        decoration: const InputDecoration(
                                          labelText: 'Email atau nama pengguna',
                                          prefixIcon: Icon(
                                              Icons.person_outline_rounded,
                                              size: 19),
                                        ),
                                        autocorrect: false,
                                        textInputAction: TextInputAction.next,
                                        enableSuggestions: false,
                                        keyboardType:
                                            TextInputType.emailAddress,
                                      ),
                                      const SizedBox(height: 12),
                                      TextField(
                                        controller: _password,
                                        obscureText: !_showPassword,
                                        decoration: InputDecoration(
                                          labelText: 'Kata sandi',
                                          prefixIcon: const Icon(
                                              Icons.lock_outline_rounded,
                                              size: 19),
                                          suffixIcon: IconButton(
                                            tooltip: _showPassword
                                                ? 'Sembunyikan kata sandi'
                                                : 'Tampilkan kata sandi',
                                            icon: Icon(
                                              _showPassword
                                                  ? Icons.visibility_off_rounded
                                                  : Icons.visibility_rounded,
                                              size: 19,
                                            ),
                                            onPressed: () => setState(() =>
                                                _showPassword = !_showPassword),
                                          ),
                                        ),
                                        autocorrect: false,
                                        enableSuggestions: false,
                                        onSubmitted: (_) => _submit(),
                                      ),
                                      if (_error.isNotEmpty) ...[
                                        const SizedBox(height: 12),
                                        Callout(tone: 'error', text: _error),
                                      ],
                                      for (final h in _hints)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(top: 6),
                                          child: Text(h,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall),
                                        ),
                                      const SizedBox(height: 18),
                                      FilledButton(
                                        onPressed: _submitting ? null : _submit,
                                        child: _submitting
                                            ? const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2.2,
                                                  color: Colors.white,
                                                ),
                                              )
                                            : const Text('Masuk'),
                                      ),
                                      ExpansionTile(
                                        tilePadding: EdgeInsets.zero,
                                        title: const Text('Pengaturan koneksi',
                                            style: TextStyle(fontSize: 12)),
                                        children: [
                                          TextField(
                                            controller: _host,
                                            decoration: InputDecoration(
                                              labelText: 'Server',
                                              hintText: 'https://',
                                              prefixIcon: const Icon(
                                                  Icons.dns_outlined,
                                                  size: 19),
                                              suffixIcon: Padding(
                                                padding: const EdgeInsets.only(
                                                    right: 6),
                                                child: TextButton(
                                                  onPressed:
                                                      _pinging ? null : _doPing,
                                                  child: Text(
                                                      _pinging ? '…' : 'Uji'),
                                                ),
                                              ),
                                            ),
                                            autocorrect: false,
                                            enableSuggestions: false,
                                            onSubmitted: (_) => _doPing(),
                                          ),
                                          if (_pingText.isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                  top: 6, left: 4),
                                              child: Row(children: [
                                                Icon(
                                                  _pingColor == AppColors.income
                                                      ? Icons
                                                          .check_circle_rounded
                                                      : Icons
                                                          .info_outline_rounded,
                                                  size: 13,
                                                  color: _pingColor,
                                                ),
                                                const SizedBox(width: 5),
                                                Expanded(
                                                  child: Text(
                                                    _pingText,
                                                    style: TextStyle(
                                                        fontSize: 11.5,
                                                        height: 1.4,
                                                        color: _pingColor),
                                                  ),
                                                ),
                                              ]),
                                            ),
                                          const SizedBox(height: 12),
                                        ],
                                      ),
                                    ]),
                              ),
                            ]),
                      ),
                    )),
          )),
        ]),
      ),
    );
  }
}
