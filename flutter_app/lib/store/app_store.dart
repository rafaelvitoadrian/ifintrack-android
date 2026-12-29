/// Cache akun memiliki TTL 60 detik dan satu kantong aktif untuk seluruh mobile.
/// Pengguna memilih kantong sendiri; akun pertama tidak diaktifkan otomatis.
library;

import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:flutter/foundation.dart';

import '../service/api.dart';
import '../service/api_error.dart';
import '../service/session_store.dart';
import '../util/columnar.dart' show toNum;
import '../util/list_page.dart';
import '../util/request_cache.dart';

const accountCacheMs = 60 * 1000;

class AppStore extends ChangeNotifier {
  static final AppStore instance = AppStore._();
  AppStore._();

  /// Halaman pertama daftar kantong; [accountsTotal] menghitung semuanya.
  List<Map<String, dynamic>> _accounts = [];
  int _accountsTotal = 0;
  num? _totalBalance;

  /// Kantong aktif yang berada di luar halaman pertama.
  Map<String, dynamic>? _selected;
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
    _accountsTotal = 0;
    _totalBalance = null;
    _selected = null;
    _accountsAt = 0;
    _activeAccountId = null;
    _accountsError = null;
    _pendingAccounts = null;
    _trx.clear();
    _cat.clear();
  }

  List<Map<String, dynamic>> get accounts => _accounts;
  int get accountsTotal => _accountsTotal;

  /// Total saldo semua kantong; null bila server tidak dapat menjumlahkannya.
  num? get totalBalance => _totalBalance;
  Object? get accountsError => _accountsError;
  int? get activeAccountId => _activeAccountId;
  bool get pickerOpen => _pickerOpen;

  Map<String, dynamic>? get activeAccount {
    final id = _activeAccountId;
    if (id == null) return null;
    for (final a in [..._accounts, if (_selected != null) _selected!]) {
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

  void _setAccounts(ListPage page) {
    _accounts = page.rows;
    _accountsTotal = page.total;
    _totalBalance = toNum(page.summary['saldo']);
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
  List<Map<String, dynamic>>? cachedKategori(String id) {
    _ensureScope();
    return _cat.peek(id);
  }

  /// Semua transaksi; hanya untuk laporan pada server tanpa endpoint laporan.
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

  /// Siapkan kategori untuk formulir transaksi tanpa menahan layar.
  void prefetchKategori(String id) {
    loadKategori(id).then((_) {}, onError: (_) {});
  }

  /// Saldo dihitung server dari transaksi, jadi daftar kantong ikut basi.
  void invalidateData(String id) {
    _trx.invalidate(id);
    _cat.invalidate(id);
    dataRevision++;
    _expireAccounts();
  }

  void _expireAccounts() {
    _generation++;
    _accountsAt = 0;
    _pendingAccounts = null;
  }

  /// Refresh data while keeping the user's explicit account selection.
  void refresh({bool notify = false}) {
    dataRevision++;
    _expireAccounts();
    _trx.clear();
    _cat.clear();
    if (notify) notifyListeners();
  }

  // Snapshot mempertahankan kantong terpilih saat endpoint daftar gagal.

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
          _accountsTotal = 1;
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

  /// [account] disertakan bila kantong dipilih dari hasil pencarian.
  void setActiveAccount(int? id, {Map<String, dynamic>? account}) {
    _activeAccountId = id;
    if (account != null) _selected = account;
    _persistActive();
    notifyListeners();
  }

  void setPickerOpen(bool open) {
    _pickerOpen = open;
    notifyListeners();
  }

  /// Kegagalan refresh tidak membuang akun tersimpan atau pilihan kantong.
  Future<List<Map<String, dynamic>>> load({bool force = false}) async {
    _ensureScope();
    if (!force) {
      final c = cached();
      if (c != null) return c;
    }
    if (_pendingAccounts != null) return _pendingAccounts!;
    final generation = _generation;
    late final Future<List<Map<String, dynamic>>> task;
    task = api.pageAkun().then((page) {
      if (generation == _generation) _setAccounts(page);
      return page.rows;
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

  /// Seluruh kantong, untuk pilihan yang tidak memakai pencarian.
  Future<List<Map<String, dynamic>>> loadAll() async {
    final list = await load();
    return list.length < _accountsTotal ? api.listAkun() : list;
  }

  /// Baca ulang kantong aktif di luar halaman pertama; null bila sudah tidak ada.
  Future<Map<String, dynamic>?> _loadSelected(int id) async {
    final generation = _generation;
    try {
      final account = await api.getAkun('$id');
      if (generation == _generation) _selected = account;
      return account;
    } on ApiError catch (e) {
      if (e.status >= 400 && e.status < 500) return null;
      final known = _selected;
      if (known != null && toNum(known['id']) == id) return known;
      rethrow;
    }
  }

  /// Akun pertama tidak diaktifkan otomatis; gate menunggu pilihan pengguna.
  Future<GateState> evaluateGate() async {
    List<Map<String, dynamic>> list;
    try {
      list = await load();
    } on Object catch (err) {
      // Bedakan daftar yang gagal dimuat dari daftar kosong pada layar gate.
      return GateState(
          status: GateStatus.gate, stale: false, listLength: 0, error: err);
    }
    if (list.isEmpty) return const GateState(status: GateStatus.noAccounts);
    final id = _activeAccountId;
    Map<String, dynamic>? match;
    for (final a in list) {
      if (id != null && toNum(a['id']) == id) match = a;
    }
    if (match == null && id != null && list.length < _accountsTotal) {
      try {
        match = await _loadSelected(id);
      } on Object catch (err) {
        return GateState(
            status: GateStatus.gate, listLength: _accountsTotal, error: err);
      }
    }
    if (match == null) {
      return GateState(
          status: GateStatus.gate,
          stale: id != null,
          listLength: _accountsTotal);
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
