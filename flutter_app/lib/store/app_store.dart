/// store/app_store.dart - Gabungan padanan accountsStore.js (cache daftar
/// akun TTL 60 detik + pemilih akun aktif) dan tab akun per "workspace".
///
/// Perbedaan desain dari web: web memakai tab ala browser (maks 12, tiap tab
/// punya akun aktif sendiri). Di mobile pola tab tidak natural, jadi dipakai
/// SATU akun aktif global yang dipilih lewat AccountPicker - perilaku gate
/// ("jangan pilih akun diam-diam") dipertahankan persis.
library;

import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:flutter/foundation.dart';

import '../service/api.dart';
import '../service/session_store.dart';
import '../util/columnar.dart' show toNum;
import '../util/request_cache.dart';

const accountCacheMs = 60 * 1000;

class AppStore extends ChangeNotifier {
  static final AppStore instance = AppStore._();
  AppStore._();

  List<Map<String, dynamic>> _accounts = [];
  int _accountsAt = 0;
  Object? _accountsError;
  int? _activeAccountId;
  bool _pickerOpen = false;
  int dataRevision = 0;
  int _generation = 0;
  String _scope = '';
  Future<List<Map<String, dynamic>>>? _pendingAccounts;
  String get _currentScope =>
      '${SessionStore.instance.host}\n${SessionStore.instance.identity}';
  String get _currentSession =>
      '$_currentScope\n${SessionStore.instance.token}';
  void ensureSession() => _ensureScope();
  void _ensureScope() {
    if (_scope == _currentSession) return;
    _scope = _currentSession;
    _resetMemory();
  }

  void _resetMemory() {
    _generation++;
    _accounts = [];
    _accountsAt = 0;
    _activeAccountId = null;
    _accountsError = null;
    _pendingAccounts = null;
    _trx.clear();
    _cat.clear();
  }

  List<Map<String, dynamic>> get accounts => _accounts;
  Object? get accountsError => _accountsError;
  int? get activeAccountId => _activeAccountId;
  bool get pickerOpen => _pickerOpen;

  Map<String, dynamic>? get activeAccount {
    final id = _activeAccountId;
    if (id == null) return null;
    for (final a in _accounts) {
      if (toNum(a['id']) == id) return a;
    }
    return null;
  }

  /// cached() web: null bila kosong atau lebih tua dari TTL.
  List<Map<String, dynamic>>? cached() {
    if (_accountsAt == 0 ||
        DateTime.now().millisecondsSinceEpoch - _accountsAt > accountCacheMs) {
      return null;
    }
    return _accounts;
  }

  void setAccounts(List<Map<String, dynamic>> list) {
    _accounts = list;
    _accountsAt = DateTime.now().millisecondsSinceEpoch;
    _accountsError = null;
    notifyListeners();
  }

  /// Tambahkan/ganti satu akun di cache (dipakai saat kantong diambil
  /// langsung lewat GET by-id ketika endpoint daftar sedang bermasalah).
  void addAccount(Map<String, dynamic> account) {
    final id = toNum(account['id']);
    final next = [
      for (final a in _accounts)
        if (toNum(a['id']) != id) a,
      account,
    ];
    _accounts = next;
    _accountsAt = DateTime.now().millisecondsSinceEpoch;
    _accountsError = null;
    notifyListeners();
  }

  void invalidate() {
    _resetMemory();
    _persistActive();
    notifyListeners();
  }

  final _trx = RequestCache<List<Map<String, dynamic>>>();
  final _cat = RequestCache<List<Map<String, dynamic>>>();
  List<Map<String, dynamic>>? cachedTransaksi(String id) {
    _ensureScope();
    return _trx.peek(id);
  }

  List<Map<String, dynamic>>? cachedKategori(String id) {
    _ensureScope();
    return _cat.peek(id);
  }

  Future<List<Map<String, dynamic>>> loadTransaksi(String id,
      {bool force = false}) {
    _ensureScope();
    return _trx.load(id, () => api.listTransaksi(id), force: force);
  }

  Future<List<Map<String, dynamic>>> loadKategori(String id,
      {bool force = false}) {
    _ensureScope();
    return _cat.load(id, () => api.listKategori(id), force: force);
  }

  void invalidateData(String id) {
    _trx.invalidate(id);
    _cat.invalidate(id);
    dataRevision++;
  }

  /// Refresh data while keeping the user's explicit account selection.
  void refresh({bool notify = false}) {
    dataRevision++;
    _generation++;
    _accountsAt = 0;
    _pendingAccounts = null;
    _trx.clear();
    _cat.clear();
    if (notify) notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Persistensi kantong aktif.
  //
  // Disimpan bersama snapshot barisnya. Alasan: endpoint daftar akun bisa
  // membalas HTTP 500 sementara GET by-id tetap normal. Tanpa snapshot,
  // aplikasi kehilangan kantong aktif setiap kali dibuka ulang dan pengguna
  // terpaksa memilih ulang.
  // ---------------------------------------------------------------------------

  Future<void> restore() async {
    _ensureScope();
    final all = await SessionStore.instance.storage.readAll();
    if (all['akun.active.scope'] != _currentScope) return;
    final id = int.tryParse(all['akun.active.id'] ?? '');
    final snapshot = all['akun.active.json'] ?? '';
    if (snapshot.isNotEmpty) {
      try {
        final decoded = jsonDecode(snapshot);
        if (decoded is Map) {
          _accounts = [Map<String, dynamic>.from(decoded)];
          _accountsAt = DateTime.now().millisecondsSinceEpoch;
        }
      } catch (_) {/* snapshot rusak -> abaikan */}
    }
    if (id != null && _accounts.any((a) => toNum(a['id'])?.toInt() == id)) {
      _activeAccountId = id;
    }
    notifyListeners();
  }

  Future<void> _persistActive() async {
    final account = activeAccount;
    await SessionStore.instance.storage
        .write('akun.active.scope', _currentScope);
    if (account == null) {
      await SessionStore.instance.storage.delete('akun.active.id');
      await SessionStore.instance.storage.delete('akun.active.json');
      return;
    }
    await SessionStore.instance.storage
        .write('akun.active.id', '${toNum(account['id'])?.toInt() ?? ''}');
    await SessionStore.instance.storage
        .write('akun.active.json', jsonEncode(account));
  }

  void setActiveAccount(int? id) {
    _activeAccountId = id;
    _persistActive();
    notifyListeners();
  }

  void setPickerOpen(bool open) {
    _pickerOpen = open;
    notifyListeners();
  }

  /// load web: pakai cache kecuali force; error disimpan lalu dilempar.
  ///
  /// Tambahan penting: bila daftar GAGAL dimuat tetapi kita sudah punya akun
  /// (dari cache lama atau dari pemilihan manual lewat ID), akun itu dipakai
  /// apa adanya. Tanpa ini, cache yang kedaluwarsa (60 detik) akan membuat
  /// aplikasi melempar pengguna kembali ke gate setiap kali endpoint
  /// GET /api/v1/akunkeuangan membalas 500 - padahal kantongnya sudah dipilih.
  Future<List<Map<String, dynamic>>> load({bool force = false}) async {
    _ensureScope();
    if (!force) {
      final c = cached();
      if (c != null) return c;
    }
    if (_pendingAccounts != null) return _pendingAccounts!;
    final generation = _generation;
    late final Future<List<Map<String, dynamic>>> task;
    task = api.listAkun().then((list) {
      if (generation == _generation) setAccounts(list);
      return list;
    }).catchError((Object error) {
      if (generation != _generation) throw error;
      _accountsError = error;
      notifyListeners();
      if (_accounts.isNotEmpty) return _accounts;
      throw error;
    }).whenComplete(() {
      if (identical(_pendingAccounts, task)) _pendingAccounts = null;
    });
    _pendingAccounts = task;
    return task;
  }

  /// evaluate (useAccountGate web):
  ///   loading -> no-accounts -> gate (pilih manual) -> ready.
  /// Akun pertama TIDAK dipakai diam-diam.
  Future<GateState> evaluateGate() async {
    List<Map<String, dynamic>> list;
    try {
      list = await load();
    } on Object catch (err) {
      // Jangan sembunyikan kegagalan: layar gate perlu tahu bahwa daftar
      // kantong GAGAL dimuat (mis. HTTP 500 FIND_ALL_BY_EMAIL) supaya bisa
      // menawarkan jalan lain, bukan seolah-olah belum punya kantong.
      return GateState(
          status: GateStatus.gate, stale: false, listLength: 0, error: err);
    }
    if (list.isEmpty) return const GateState(status: GateStatus.noAccounts);
    final valid = _activeAccountId != null &&
        list.any((a) => toNum(a['id']) == _activeAccountId);
    if (!valid) {
      return GateState(
          status: GateStatus.gate,
          stale: _activeAccountId != null,
          listLength: list.length);
    }
    Map<String, dynamic>? match;
    for (final a in list) {
      if (toNum(a['id']) == _activeAccountId) {
        match = a;
        break;
      }
    }
    return GateState(status: GateStatus.ready, account: match);
  }
}

enum GateStatus { loading, noAccounts, gate, ready }

class GateState {
  final GateStatus status;
  final Map<String, dynamic>? account;
  final bool stale;
  final int listLength;

  /// Error saat memuat daftar kantong (null bila daftar berhasil dibaca).
  final Object? error;
  const GateState(
      {this.status = GateStatus.loading,
      this.account,
      this.stale = false,
      this.listLength = 0,
      this.error});
}
