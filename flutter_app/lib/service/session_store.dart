/// Sesi memakai secure storage; token tidak disalin ke berkas preferensi.
/// JWT tanpa exp memakai TTL fallback dari konfigurasi.
library;

import 'package:flutter/foundation.dart';

import '../config.dart';
import '../util/format.dart' show decodeJwt;
import 'kv_store.dart';

const _sessionKeys = {
  'host': 'akun.session.host',
  'identity': 'akun.session.identity',
  'loginMode': 'akun.session.loginMode',
  'aiHost': 'akun.agent.host',
  'debug': 'akun.ui.debug',
  'rawJson': 'akun.ui.rawJson',
  'theme': 'akun.ui.theme',
};

class SessionStore extends ChangeNotifier {
  static final SessionStore instance = SessionStore._();
  SessionStore._();

  /// Dua lapis: Keystore (utama) + berkas privat (cadangan). Lihat kv_store.dart.
  final _storage = KvStore.instance;

  KvStore get storage => _storage;

  /// Menandai preferensi yang memakai cadangan saat Keystore tidak tersedia.
  bool get storageDegraded => _storage.usingFallback;

  String _host = Cfg.defaultHost;
  String _identity = '';
  String _loginMode = 'v2';
  String _token = '';
  int _loginAt = 0;
  String _aiHost = Cfg.defaultAiHost;
  bool _debugMode = false;
  bool _showRawJson = true;
  String _themeMode = 'light'; // light | dark | system
  bool _loaded = false;

  String get host => _host;
  String get identity => _identity;
  String get loginMode => _loginMode;
  String get token => _token;
  int get loginAt => _loginAt;
  String get aiHost => _aiHost;

  /// Preferensi debug tidak menggantikan izin API Logging dari backend.
  bool get debugMode => _debugMode;

  bool get showRawJson => _showRawJson;
  String get themeMode => _themeMode;
  bool get loaded => _loaded;
  bool get isLoggedIn => _token.isNotEmpty;

  /// Padanan normalizeHost: skema boleh kosong -> http://, buang trailing slash.
  static String normalizeHost(String raw) {
    var host = raw.trim();
    if (host.isEmpty) return Cfg.defaultHost;
    if (!RegExp(r'^https?:\/\/', caseSensitive: false).hasMatch(host)) {
      host = 'http://$host';
    }
    return host.replaceAll(RegExp(r'/+$'), '');
  }

  Future<void> load() async {
    if (_loaded) return;
    try {
      // readAll(): satu panggilan untuk semua key (bukan 8 berurutan).
      final all = await _storage.readAll();
      final token = all['akun.session.token'];
      final loginAt = all['akun.session.loginAt'];
      final host = all[_sessionKeys['host']!];
      final identity = all[_sessionKeys['identity']!];
      final aiHost = all['akun.agent.host'];
      final debug = all[_sessionKeys['debug']!];
      final rawJson = all[_sessionKeys['rawJson']!];
      final theme = all[_sessionKeys['theme']!];
      _token = token ?? '';
      _loginAt = int.tryParse(loginAt ?? '') ?? 0;
      final savedHost =
          normalizeHost((host ?? '').isEmpty ? Cfg.defaultHost : host!);
      final migrateDefault =
          savedHost == 'https://api-fintrack.rafaelvito.online' &&
              savedHost != Cfg.defaultHost;
      _host = migrateDefault ? Cfg.defaultHost : savedHost;
      if (migrateDefault) {
        // A token from the old backend must never be sent to the new origin.
        _token = '';
        _loginAt = 0;
        await _storage.delete('akun.session.token');
        await _storage.delete('akun.session.loginAt');
        await _storage.write(_sessionKeys['host']!, _host);
      }
      _identity = identity ?? '';
      _loginMode = 'v2';
      _aiHost = aiHost == null
          ? Cfg.defaultAiHost
          : aiHost.trim().isEmpty
              ? ''
              : normalizeHost(aiHost);
      // Old gateway preferences cannot override the agent-service contract.
      for (final key in [
        'akun.ai.host',
        'akun.ai.routerBase',
        'akun.ai.routerModel',
        'akun.ai.cloudGatewayMigration'
      ]) {
        if (all.containsKey(key)) await _storage.delete(key);
      }
      _debugMode = debug == '1';
      _showRawJson = rawJson != '0';
      _themeMode = (theme == 'dark' || theme == 'system') ? theme! : 'light';
    } catch (_) {
      // Secure storage tidak tersedia / key rusak -> jalan dengan nilai default
      // (memori saja). Aplikasi tetap bisa dipakai, pengguna tinggal login.
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> _write(String key, String value) async {
    await _storage.write(key, value);
  }

  Future<void> setHost(String raw) async {
    final nextHost = normalizeHost(raw);
    if (nextHost != _host) {
      _token = '';
      _loginAt = 0;
      await _storage.delete('akun.session.token');
      await _storage.delete('akun.session.loginAt');
    }
    _host = nextHost;
    await _write(_sessionKeys['host']!, _host);
    notifyListeners();
  }

  Future<void> setAiHost(String raw) async {
    final uri = Uri.tryParse(raw.trim());
    if (raw.trim().isNotEmpty &&
        (uri == null ||
            uri.scheme != 'https' ||
            uri.host.isEmpty ||
            uri.userInfo.isNotEmpty ||
            uri.hasQuery ||
            uri.hasFragment ||
            (uri.path.isNotEmpty && uri.path != '/'))) {
      throw ArgumentError(
          'Isi origin HTTPS agent-service tanpa path atau key.');
    }
    _aiHost = raw.trim().isEmpty ? '' : normalizeHost(raw);
    await _write('akun.agent.host', _aiHost);
    notifyListeners();
  }

  Future<void> setIdentity(String value) async {
    _identity = value;
    await _write(_sessionKeys['identity']!, _identity);
    notifyListeners();
  }

  Future<void> setDebugMode(bool value) async {
    _debugMode = value;
    await _write(_sessionKeys['debug']!, value ? '1' : '0');
    notifyListeners();
  }

  Future<void> setShowRawJson(bool value) async {
    _showRawJson = value;
    await _write(_sessionKeys['rawJson']!, value ? '1' : '0');
    notifyListeners();
  }

  Future<void> setThemeMode(String mode) async {
    _themeMode = (mode == 'dark' || mode == 'system') ? mode : 'light';
    await _write(_sessionKeys['theme']!, _themeMode);
    notifyListeners();
  }

  Future<void> setLoginMode(String mode) async {
    _loginMode = 'v2';
    await _write(_sessionKeys['loginMode']!, _loginMode);
    notifyListeners();
  }

  Future<void> setSession(String token, String identity, {int? loginAt}) async {
    _token = token;
    _identity = identity.isNotEmpty ? identity : _identity;
    _loginAt = loginAt ?? DateTime.now().millisecondsSinceEpoch;
    await _write('akun.session.token', _token);
    await _write('akun.session.loginAt', '$_loginAt');
    if (identity.isNotEmpty) await _write(_sessionKeys['identity']!, _identity);
    notifyListeners();
  }

  Future<void> clearSession() async {
    _token = '';
    _loginAt = 0;
    notifyListeners();
    await _storage.delete('akun.session.token');
    await _storage.delete('akun.session.loginAt');
    notifyListeners();
  }

  /// tokenInfo (web): subject, iat, exp dari JWT; fallback TTL 120 menit.
  DateTime? get expiresAt {
    if (_token.isEmpty) return null;
    final payload = decodeJwt(_token);
    final exp = payload?['exp'];
    if (exp is num && exp > 0) {
      return DateTime.fromMillisecondsSinceEpoch((exp * 1000).toInt());
    }
    if (_loginAt > 0) {
      return DateTime.fromMillisecondsSinceEpoch(
          _loginAt + Cfg.tokenTtlMinutes * 60000);
    }
    return null;
  }

  bool get isTokenExpired {
    final exp = expiresAt;
    if (exp == null) return false;
    return exp.isBefore(DateTime.now());
  }

  Map<String, dynamic>? get jwtPayload =>
      _token.isEmpty ? null : decodeJwt(_token);

  Future<void> clearAllUiData() async {
    for (final k in _sessionKeys.values) {
      await _storage.delete(k);
    }
    await _storage.delete('akun.agent.host');
    await clearSession();
    _host = Cfg.defaultHost;
    _identity = '';
    _loginMode = 'v2';
    _aiHost = Cfg.defaultAiHost;
    _debugMode = false;
    _showRawJson = true;
    _themeMode = 'light';
    notifyListeners();
  }
}
