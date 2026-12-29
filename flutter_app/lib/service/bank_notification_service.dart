/// Durable bank-notification drafts. A timed-out write is reconciled, never
/// blindly repeated: the backend does not promise idempotent transaction POSTs.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../config.dart';
import '../features.dart';
import '../util/finance_dto.dart';
import 'access_store.dart';
import 'http_client.dart';
import 'payload.dart';
import 'session_store.dart';

class BankNotificationItem {
  final Map<String, dynamic> data;
  BankNotificationItem(Map<String, dynamic> data)
      : data = Map.unmodifiable(data);
  String get id => '${data['id'] ?? ''}';
  String get bank => '${data['bank'] ?? 'Bank'}';
  num get amount => _number(data['userAmount'] ?? data['amount']);
  num get fee => _number(data['fee']);
  String get description =>
      '${data['userDescription'] ?? data['description'] ?? ''}';
  int get direction {
    final value = data['userDirection'] ?? data['direction'];
    if (value == 'income' || _number(value) == 1) return 1;
    if (value == 'expense' || _number(value) == 2) return 2;
    return 0;
  }

  DateTime get occurredAt => DateTime.fromMillisecondsSinceEpoch(
      _number(data['transactionDate'] ?? data['occurredAt']).toInt());
  String get state {
    final value = '${data['status'] ?? 'queued'}';
    return value == 'pending' ? 'queued' : value;
  }

  String get accountId => '${data['accountId'] ?? ''}';
  String get categoryId => '${data['categoryId'] ?? ''}';
  String get lastError => '${data['lastError'] ?? ''}';
  String get marker => '[IFINBANK:$id]';
  String get possibleDuplicateId => '${data['possibleDuplicateId'] ?? ''}';
  int get duplicateCount => _number(data['duplicateCount']).toInt();
  bool get duplicateReviewed => data['duplicateReviewed'] == true;
  bool get isPending => !['saved', 'ignored'].contains(state);
  bool get canEdit => state == 'queued';
  static num _number(Object? value) =>
      value is num ? value : num.tryParse('$value') ?? 0;
}

enum BankSubmitState { saved, reconciled, queued, uncertain, blocked }

class BankSubmitResult {
  final BankSubmitState state;
  final String message;
  const BankSubmitResult(this.state, this.message);
  bool get saved =>
      state == BankSubmitState.saved || state == BankSubmitState.reconciled;
}

/// Immutable session snapshot; only owner (host + identity) reaches native disk.
class BankSession {
  final String host, identity, token;
  final bool authenticated;
  const BankSession(this.host, this.identity, this.token,
      {this.authenticated = true});
  String get owner => authenticated && identity.trim().isNotEmpty
      ? jsonEncode(
          [SessionStore.normalizeHost(host), identity.trim().toLowerCase()])
      : '';
  String get requestScope => '$owner\n$token';
  static BankSession current() {
    final s = SessionStore.instance;
    final subject = '${s.jwtPayload?['sub'] ?? ''}'.trim();
    return BankSession(s.host, subject.isEmpty ? s.identity : subject, s.token,
        authenticated: s.isLoggedIn && !s.isTokenExpired);
  }
}

abstract class BankNotificationBridge {
  Future<Object?> invoke(String method, [Map<String, dynamic>? args]);
  Stream<dynamic> get events;
}

class _NativeBankBridge implements BankNotificationBridge {
  static const _channel = MethodChannel('ifintrack/bank_notifications');
  static const _events = EventChannel('ifintrack/bank_notification_events');
  @override
  Future<Object?> invoke(String method, [Map<String, dynamic>? args]) =>
      _channel.invokeMethod<Object?>(method, args);
  @override
  Stream<dynamic> get events => _events.receiveBroadcastStream();
}

abstract class BankNotificationBackend {
  Future<bool> refreshPermissions(BankSession session);
  Future<List<Map<String, dynamic>>> accounts(BankSession session);
  Future<List<Map<String, dynamic>>> categories(
      BankSession session, String account);

  /// Transaksi yang memuat [marker]; dua baris cukup untuk mendeteksi ganda.
  Future<List<Map<String, dynamic>>> transactions(
      BankSession session, String account, String marker);
  Future<void> create(BankSession session, Map<String, dynamic> payload);
}

class _ApiBankBackend implements BankNotificationBackend {
  RequestOpts _opts(BankSession s,
          {Map<String, String>? query, Object? json, int? timeout}) =>
      RequestOpts(
          host: s.host,
          auth: false,
          headers: {'Authorization': 'Bearer ${s.token}'},
          query: query,
          json: json,
          timeoutMs: timeout);
  Future<List<Map<String, dynamic>>> _rows(String path, BankSession session,
      [Map<String, String>? query]) async {
    final value =
        financeRecord((await get(path, _opts(session, query: query))).data);
    if (value is! List) {
      throw StateError(
          'Daftar backend belum lengkap. Coba periksa lagi nanti.');
    }
    return value
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  @override
  Future<bool> refreshPermissions(BankSession session) async {
    await AccessStore.instance.load();
    return AccessStore.instance.can('transaksi', 'initiate') &&
        AccessStore.instance.can('akun') &&
        AccessStore.instance.can('kategori');
  }

  @override
  Future<List<Map<String, dynamic>>> accounts(BankSession session) async =>
      (await _rows(Cfg.akunList, session)).map(normalizeAccount).toList();
  @override
  Future<List<Map<String, dynamic>>> categories(
          BankSession session, String account) async =>
      (await _rows(Cfg.categoryList, session, {'idAkun': account}))
          .map(normalizeCategory)
          .toList();
  @override
  Future<List<Map<String, dynamic>>> transactions(
          BankSession session, String account, String marker) async =>
      (await _rows(Cfg.transaksiList, session,
              {'idAkun': account, 'search': marker, 'limit': '2'}))
          .map(normalizeTransaction)
          .toList();
  @override
  Future<void> create(BankSession session, Map<String, dynamic> payload) async {
    await post(Cfg.transaksiBase,
        _opts(session, json: payload, timeout: Cfg.writeTimeoutMs));
  }
}

class BankNotificationService extends ChangeNotifier {
  static final instance = BankNotificationService._(
      _NativeBankBridge(), _ApiBankBackend(), BankSession.current);
  BankNotificationService._(this._bridge, this._backend, this._session);
  @visibleForTesting
  BankNotificationService.forTesting(
      {required BankNotificationBridge bridge,
      required BankNotificationBackend backend,
      required BankSession Function() session})
      : this._(bridge, backend, session);

  final BankNotificationBridge _bridge;
  final BankNotificationBackend _backend;
  final BankSession Function() _session;
  StreamSubscription<dynamic>? _subscription;
  bool _started = false, _disposed = false, _refreshing = false;
  bool _refreshAgain = false;
  String _loadedOwner = '', _loadedScope = '';
  List<BankNotificationItem> _items = [];
  final Set<String> _busy = {};
  bool supported = false, enabled = false, permissionGranted = false;
  bool notificationsGranted = false, connected = false, queueFull = false;
  bool loading = false;
  String? error, attentionId;
  String protection = 'android_keystore';
  List<BankNotificationItem> get items => List.unmodifiable(_items);
  String get owner => _session().owner;
  int get pendingCount => _items.where((e) => e.isPending).length;
  bool busy(String id) => _busy.contains(id);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  bool _current(BankSession s) =>
      s.owner.isNotEmpty && s.requestScope == _session().requestScope;
  void _check(BankSession s) {
    if (!_current(s))
      throw StateError('Sesi berubah. Buka ulang draf pada akun yang sesuai.');
  }

  BankNotificationItem? _find(String id) {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  Future<void> start() async {
    if (!bankNotificationsAvailable) return;
    if (!_started) {
      _started = true;
      SessionStore.instance.addListener(_sessionChanged);
      _subscription = _bridge.events.listen((event) {
        if (event is Map && ['captured', 'open'].contains(event['type'])) {
          attentionId = '${event['id'] ?? ''}';
        }
        unawaited(refresh());
      }, onError: (_) {});
    }
    await refresh();
    try {
      final id = await _bridge.invoke('consumeOpenId');
      if (id is String && (id == 'inbox' || _find(id)?.isPending == true)) {
        attentionId = id;
        _notify();
      }
    } on Object {/* Older native builds have no pending open intent. */}
  }

  void _sessionChanged() {
    if (_loadedScope == _session().requestScope) return;
    _items = [];
    attentionId = null;
    enabled = false;
    _notify();
    unawaited(refresh());
  }

  String? consumeAttention() {
    final id = attentionId;
    attentionId = null;
    return id;
  }

  Future<void> refresh() async {
    if (!bankNotificationsAvailable) return;
    if (_refreshing) {
      _refreshAgain = true;
      return;
    }
    _refreshing = true;
    loading = true;
    _notify();
    final session = _session();
    try {
      await _bridge.invoke('syncOwner', {'owner': session.owner});
      if (session.requestScope != _session().requestScope) return;
      final raw = await _bridge.invoke('status', {'owner': session.owner});
      if (session.requestScope != _session().requestScope) return;
      final status = raw is Map ? raw : const {};
      protection = '${status['protection'] ?? 'android_keystore'}';
      supported = status['supported'] == true;
      permissionGranted = status['permissionGranted'] == true;
      notificationsGranted = status['notificationsGranted'] == true;
      connected = status['connected'] == true;
      queueFull = status['queueFull'] == true;
      enabled = status['enabled'] == true && status['ownerMatches'] != false;
      if (session.owner.isEmpty || status['ownerMatches'] == false)
        enabled = false;
      if (session.requestScope != _session().requestScope) return;
      final rows = session.owner.isEmpty
          ? const []
          : await _bridge.invoke('list', {'owner': session.owner});
      if (session.requestScope != _session().requestScope) return;
      _loadedOwner = session.owner;
      _loadedScope = session.requestScope;
      _items = rows is List
          ? rows
              .whereType<Map>()
              .map((e) => BankNotificationItem(Map<String, dynamic>.from(e)))
              .where((e) => e.id.isNotEmpty)
              .toList()
          : [];
      for (final item in List<BankNotificationItem>.from(_items)) {
        if (item.state == 'saving' && !busy(item.id)) {
          await _patch(session, item.id, {
            'status': 'uncertain',
            'lastError':
                'Pengiriman sebelumnya terputus. Periksa hasil sebelum mencoba lagi.'
          });
        }
      }
      if (attentionId != null &&
          attentionId != 'inbox' &&
          _find(attentionId!)?.isPending != true) attentionId = null;
      error = '${status['lastError'] ?? ''}'.isEmpty
          ? null
          : '${status['lastError']}';
    } on MissingPluginException {
      supported = false;
      _items = [];
      error = 'Penerimaan notifikasi tersedia pada aplikasi Android.';
    } on Object {
      error = 'Draf notifikasi belum dapat dibaca. Coba muat ulang.';
    } finally {
      loading = false;
      _refreshing = false;
      _notify();
      if (_refreshAgain) {
        _refreshAgain = false;
        unawaited(refresh());
      }
    }
  }

  Future<void> setEnabled(bool value) async {
    final s = _session();
    if (value && s.owner.isEmpty)
      throw StateError('Masuk sebelum mengaktifkan notifikasi bank.');
    await _bridge.invoke('setEnabled', {'enabled': value, 'owner': s.owner});
    await refresh();
  }

  Future<void> openSettings() async {
    await _bridge.invoke('openSettings');
  }

  Future<void> requestNotificationPermission() async {
    await _bridge.invoke('requestNotificationPermission');
    await refresh();
  }

  Future<BankNotificationItem> _patch(
      BankSession s, String id, Map<String, dynamic> patch) async {
    _check(s);
    final result = await _bridge
        .invoke('update', {'owner': s.owner, 'id': id, 'patch': patch});
    // Native must durably commit and return the record before a backend POST.
    if (result is! Map || '${result['id']}' != id) {
      throw StateError(
          'Draf belum tersimpan di perangkat. Pengiriman dibatalkan.');
    }
    _check(s);
    final updated = BankNotificationItem(Map<String, dynamic>.from(result));
    if (_loadedOwner == s.owner) {
      _items = [
        for (final e in _items)
          if (e.id == id) updated else e
      ];
      _notify();
    }
    return updated;
  }

  Future<void> saveDraft(BankNotificationItem item,
      {required String accountId,
      required String categoryId,
      int? direction,
      String? description,
      num? amount,
      DateTime? transactionDate,
      bool? duplicateReviewed}) async {
    final s = _session();
    _check(s);
    final current = _find(item.id);
    if (_loadedOwner != s.owner ||
        current == null ||
        !current.canEdit ||
        busy(item.id)) {
      throw StateError(
          'Draf ini sedang dikirim atau menunggu pemeriksaan hasil.');
    }
    if (amount != null && (!amount.isFinite || amount <= 0)) {
      throw StateError('Nominal harus lebih besar dari nol.');
    }
    if (direction != null &&
        direction != 0 &&
        direction != 1 &&
        direction != 2) {
      throw StateError('Pilih pemasukan atau pengeluaran.');
    }
    await _patch(s, item.id, {
      'accountId': accountId,
      'categoryId': categoryId,
      if (direction != null) 'userDirection': direction,
      if (description != null) 'userDescription': description.trim(),
      if (amount != null) 'userAmount': amount,
      if (transactionDate != null)
        'transactionDate': transactionDate.millisecondsSinceEpoch,
      if (duplicateReviewed != null) 'duplicateReviewed': duplicateReviewed,
      'lastError': ''
    });
  }

  Future<void> ignore(BankNotificationItem item) async {
    final s = _session();
    final latest = _find(item.id);
    if (latest == null || !latest.canEdit || busy(item.id)) {
      throw StateError(
          'Draf yang sudah dikirim perlu diperiksa terlebih dahulu.');
    }
    await _patch(s, item.id, {'status': 'ignored', 'lastError': ''});
  }

  Future<BankSubmitResult> submit(BankNotificationItem item) async {
    if (_busy.isNotEmpty)
      return const BankSubmitResult(BankSubmitState.blocked,
          'Tunggu pengiriman yang sedang berlangsung.');
    final s = _session();
    var latest = _find(item.id);
    if (!_current(s) || _loadedOwner != s.owner || latest == null) {
      return const BankSubmitResult(
          BankSubmitState.blocked, 'Masuk kembali untuk mengirim draf ini.');
    }
    if (latest.state == 'saved')
      return const BankSubmitResult(
          BankSubmitState.reconciled, 'Transaksi sudah tersimpan.');
    if (latest.state == 'ignored')
      return const BankSubmitResult(
          BankSubmitState.blocked, 'Draf ini telah diabaikan.');
    _busy.add(item.id);
    _notify();
    var postStarted = false;
    try {
      if (!await _backend.refreshPermissions(s)) {
        throw StateError(
            'Izin membuat transaksi atau membaca rekening/kategori tidak tersedia.');
      }
      _check(s);
      final accountId =
          '${latest.data['attemptedAccountId'] ?? latest.accountId}';
      if (accountId.isEmpty || latest.categoryId.isEmpty)
        throw StateError('Pilih rekening dan kategori terlebih dahulu.');
      if (!latest.amount.isFinite || latest.amount <= 0)
        throw StateError('Nominal harus lebih besar dari nol.');
      if (latest.direction != 1 && latest.direction != 2)
        throw StateError('Pilih arah transaksi yang sesuai.');
      if (latest.possibleDuplicateId.isNotEmpty && !latest.duplicateReviewed) {
        throw StateError(
            'Ada notifikasi yang serupa. Periksa dan konfirmasi sebelum menyimpan.');
      }
      final accounts = await _backend.accounts(s);
      _check(s);
      if (!accounts.any((row) => '${row['id']}' == accountId)) {
        throw StateError(
            'Rekening tidak tersedia untuk akun yang sedang masuk.');
      }
      final rows = await _backend.transactions(s, accountId, latest.marker);
      _check(s);
      final matches = rows
          .where((row) =>
              '${row['externalreference'] ?? ''}' == latest!.marker ||
              '${row['description'] ?? ''}'.contains(latest.marker))
          .toList();
      if (matches.length == 1) {
        await _patch(s, item.id, {
          'status': 'saved',
          'backendTransactionId': '${matches.first['id'] ?? ''}',
          'lastError': ''
        });
        return const BankSubmitResult(BankSubmitState.reconciled,
            'Transaksi ditemukan di server. Tidak dikirim ulang.');
      }
      if (matches.length > 1) {
        await _patch(s, item.id, {
          'status': 'uncertain',
          'lastError':
              'Lebih dari satu transaksi dengan penanda yang sama ditemukan. Periksa transaksi di server.'
        });
        return const BankSubmitResult(BankSubmitState.uncertain,
            'Ada transaksi ganda di server. Pengiriman dihentikan.');
      }
      if (['saving', 'uncertain'].contains(latest.state)) {
        await _patch(s, item.id, {
          'status': 'uncertain',
          'lastError':
              'Hasil belum ditemukan. Server mungkin masih memproses; periksa lagi nanti. Draf tidak dikirim ulang otomatis.'
        });
        return const BankSubmitResult(BankSubmitState.uncertain,
            'Hasil belum ditemukan. Periksa lagi nanti agar transaksi tidak tercatat dua kali.');
      }
      final categories = await _backend.categories(s, accountId);
      _check(s);
      final selected = categories
          .where((row) => '${row['id']}' == latest!.categoryId)
          .toList();
      if (selected.length != 1)
        throw StateError('Kategori tidak tersedia pada rekening ini.');
      final category = selected.single;
      final categoryAccount = category['akunKeuangan'];
      final categoryAccountId = category['idAkunKeuangan'] ??
          (categoryAccount is Map ? categoryAccount['id'] : null);
      if (categoryAccountId != null && '$categoryAccountId' != accountId) {
        throw StateError('Kategori tidak dimiliki rekening yang dipilih.');
      }
      if (num.tryParse(
              '${category['category_type'] ?? category['categoryType']}') !=
          latest.direction) {
        throw StateError(
            'Kategori harus sesuai arah pemasukan atau pengeluaran.');
      }
      final description =
          '${latest.description.trim()}\n${latest.marker}'.trim();
      final payload = transaksiCreate(
          name: 'Transfer ${latest.bank}',
          description: description,
          jenis: latest.direction,
          nominal: latest.amount,
          transactionDate: latest.occurredAt,
          akunId: num.tryParse(accountId) ?? accountId,
          categoryId: num.tryParse(latest.categoryId) ?? latest.categoryId,
          externalreference: latest.marker);
      latest = await _patch(s, item.id, {
        'status': 'saving',
        'lastError': '',
        'attemptedAt': DateTime.now().millisecondsSinceEpoch,
        'attemptedAccountId': accountId,
        'attemptedCategoryId': latest.categoryId,
        'attemptedDescription': description,
        'attempts':
            BankNotificationItem._number(latest.data['attempts']).toInt() + 1
      });
      _check(s);
      postStarted = true;
      await _backend.create(s, payload);
      _check(s);
      await _patch(s, item.id, {'status': 'saved', 'lastError': ''});
      return const BankSubmitResult(
          BankSubmitState.saved, 'Transaksi berhasil disimpan.');
    } on Object catch (e) {
      final uncertain =
          postStarted || ['saving', 'uncertain'].contains(latest?.state);
      final message = uncertain
          ? 'Hasil pengiriman belum pasti. Periksa hasil nanti; transaksi tidak dikirim ulang otomatis.'
          : e is StateError
              ? '${e.message}'
              : 'Koneksi belum tersedia. Draf aman di perangkat; coba lagi nanti.';
      if (_current(s)) {
        try {
          await _patch(s, item.id, {
            'status': uncertain ? 'uncertain' : 'queued',
            'lastError': message
          });
        } on Object {
          /* The durable saving marker still prevents blind retry. */
        }
      }
      return BankSubmitResult(
          uncertain ? BankSubmitState.uncertain : BankSubmitState.queued,
          message);
    } finally {
      _busy.remove(item.id);
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (_started) SessionStore.instance.removeListener(_sessionChanged);
    _subscription?.cancel();
    super.dispose();
  }
}
