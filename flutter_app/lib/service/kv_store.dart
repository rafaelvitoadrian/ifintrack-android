/// service/kv_store.dart - Penyimpanan key-value dua lapis.
///
/// Lapis 1 (utama): flutter_secure_storage (Android Keystore / EncryptedShared
/// Preferences). Ini yang dipakai bila perangkat sehat.
///
/// Lapis 2: berkas preferensi privat. Token/identitas tidak disalin ke berkas.
/// Diperlukan karena sebagian perangkat/emulator (mis. BlueStacks Android 9)
/// punya master key Keystore yang rusak permanen:
///
///     android.security.KeyStoreException: Incompatible purpose
///     the master key android-keystore://_androidx_security_master_key_
///     exists but is unusable
///
/// Pada kondisi itu setiap baca/tulis secure storage gagal, sehingga sesi
/// login hilang setiap aplikasi ditutup dan startup tertahan oleh retry.
///
/// Catatan keamanan: berkas cadangan berada di penyimpanan privat aplikasi
/// (/data/data/<package>/files), tidak bisa dibaca aplikasi lain tanpa root.
/// Tingkat perlindungannya lebih rendah dari Keystore, jadi lapis ini hanya
/// menulis bila lapis utama benar-benar tidak bisa dipakai.
library;

import 'dart:convert' show jsonDecode, jsonEncode;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

class KvStore {
  KvStore._();

  static final KvStore instance = KvStore._();

  static const _fileName = 'akun_session.json';

  final _secure = const FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
      // Bersihkan master key yang rusak alih-alih gagal terus.
      resetOnError: true,
    ),
  );

  /// false bila lapis utama terbukti tidak bisa dipakai.
  bool _secureUsable = true;
  bool get secureUsable => _secureUsable;

  /// true bila data terakhir dibaca/ditulis lewat berkas cadangan.
  bool _usingFallback = false;
  bool get usingFallback => _usingFallback;

  File? _file;
  Map<String, String>? _memory;
  Future<void> _writes = Future.value();
  Future<Map<String, String>>? _reading;

  Future<void> _serialize(Future<void> Function() action) {
    final task = _writes.then((_) => action());
    _writes = task.catchError((Object _) {});
    return task;
  }

  Future<File?> _fallbackFile() async {
    if (_file != null) return _file;
    try {
      final dir = await getApplicationSupportDirectory();
      if (!dir.existsSync()) dir.createSync(recursive: true);
      _file = File('${dir.path}/$_fileName');
      return _file;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, String>> _readFallback() async {
    try {
      final f = await _fallbackFile();
      if (f == null || !f.existsSync()) return <String, String>{};
      final raw = await f.readAsString();
      if (raw.trim().isEmpty) return <String, String>{};
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry('$k', '$v'));
      }
    } catch (_) {/* rusak -> anggap kosong */}
    return <String, String>{};
  }

  Future<void> _writeFallback(Map<String, String> values) async {
    try {
      final f = await _fallbackFile();
      if (f == null) return;
      final preferences = Map<String, String>.of(values)
        ..remove('akun.session.token')
        ..remove('akun.session.identity');
      await f.writeAsString(jsonEncode(preferences), flush: true);
    } catch (_) {}
  }

  /// Baca semua nilai. Tidak pernah melempar.
  Future<Map<String, String>> readAll() async {
    if (_memory != null) return Map.of(_memory!);
    _reading ??= _loadAll();
    return Map.of(await _reading!);
  }

  Future<Map<String, String>> _loadAll() async {
    Map<String, String> secure = <String, String>{};
    if (_secureUsable) {
      try {
        secure = await _secure.readAll().timeout(
              const Duration(seconds: 3),
              onTimeout: () => <String, String>{},
            );
      } catch (_) {
        _secureUsable = false;
      }
    }

    final fallback = await _readFallback();
    // Migrate legacy plaintext sessions into secure storage once. If Keystore
    // is unavailable, require a new login rather than retaining a disk token.
    for (final key in ['akun.session.token', 'akun.session.identity']) {
      final legacy = fallback.remove(key);
      if (legacy != null && !secure.containsKey(key) && _secureUsable) {
        try {
          await _secure
              .write(key: key, value: legacy)
              .timeout(const Duration(seconds: 3));
          secure[key] = legacy;
        } catch (_) {
          _secureUsable = false;
        }
      }
    }
    await _writeFallback(fallback);
    if (fallback.isEmpty && secure.isEmpty) {
      _usingFallback = false;
      _memory = <String, String>{};
      return _memory!;
    }
    // Nilai secure menang bila ada; sisanya dari berkas cadangan.
    _usingFallback = secure.isEmpty && fallback.isNotEmpty;
    _memory = <String, String>{...fallback, ...secure};
    return _memory!;
  }

  /// Tulis satu nilai.
  ///
  /// Preferensi boleh memakai berkas cadangan. Token dan identitas hanya
  /// berada di secure storage atau memori selama proses bila Keystore gagal.
  Future<void> write(String key, String value) =>
      _serialize(() => _write(key, value));

  Future<void> _write(String key, String value) async {
    var secureOk = false;
    if (_secureUsable) {
      try {
        await _secure
            .write(key: key, value: value)
            .timeout(const Duration(seconds: 3));
        secureOk = true;
      } catch (_) {
        _secureUsable = false;
        if (kDebugMode) {
          debugPrint('KvStore: secure storage gagal, memakai berkas cadangan.');
        }
      }
    }
    if (!secureOk) _usingFallback = true;

    final current = await readAll();
    current[key] = value;
    _memory = current;
    await _writeFallback(current);
  }

  Future<void> delete(String key) => _serialize(() => _delete(key));

  Future<void> _delete(String key) async {
    try {
      if (_secureUsable)
        await _secure.delete(key: key).timeout(const Duration(seconds: 3));
    } catch (_) {
      _secureUsable = false;
    }
    final current = await readAll();
    current.remove(key);
    _memory = current;
    await _writeFallback(current);
  }

  Future<void> deleteAll() => _serialize(_deleteAll);

  Future<void> _deleteAll() async {
    _memory = <String, String>{};
    try {
      if (_secureUsable)
        await _secure.deleteAll().timeout(const Duration(seconds: 3));
    } catch (_) {
      _secureUsable = false;
    }
    final f = await _fallbackFile();
    try {
      if (f != null && f.existsSync()) await f.delete();
    } catch (_) {}
  }
}
