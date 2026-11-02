/// service/api.dart - Padanan services/api.js (web): endpoint wrapper
/// akun/kategori/transaksi/user/audit/upload/integration/daily-schedule.
/// TIDAK ADA endpoint yang dibuat/diubah. Perilaku khusus backend dipertahankan:
///   - GET by-id bisa membalas 200 dengan body kosong -> dianggap null.
///   - freshRecord sebelum update: identRevision dari list bisa basi.
///   - Login form-urlencoded (controller @RequestParam), bukan JSON.
///   - DELETE user: hanya revisi future-ready; master selalu 500.
library;

import '../config.dart';
import '../util/finance_dto.dart';
import 'api_error.dart';
import 'http_client.dart';
import 'payload.dart' show akunCreate, akunUpdate, userCreate, userUpdate;
import 'session_store.dart';

/// Server membalas body KOSONG saat GET by-id tidak menemukan record.
/// Perlakukan sebagai "tidak ada", bukan objek kosong yang membingungkan.
Object? _fetchOrNull(Object? d) {
  if (d == null || d == '') return null;
  if (d is Map && d.isEmpty) return null;
  return d;
}

/// Baris paling segar dari server; WAJIB sebelum update.
Future<Map<String, dynamic>> _freshRecord(String path, String label,
    [RequestOpts? opts]) async {
  final res = await get(path, opts);
  final d = financeRecord(res.data);
  if (d is Map && d.isNotEmpty) return Map<String, dynamic>.from(d);
  throw ApiError('Server tidak mengembalikan data $label.',
      status: res.status, body: d);
}

Map<String, dynamic> _asMap(Object? d) =>
    d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};

/// Ambil isi payload dari semua bentuk respons yang pernah diamati:
///   {data:[...]}, {data:{...}}, {data:null}, [...], {...}, "" (kosong).
///
/// Deployment backend berbeda membungkus hasil dengan cara berbeda (kadang
/// ada `data`, kadang array langsung, kadang objek tunggal). Semua bentuk
/// diterima supaya layar tidak kosong hanya karena perbedaan amplop.
Object? _unwrap(Object? d) {
  if (d is Map) {
    if (d.containsKey('data')) return d['data'];
    return d;
  }
  return d;
}

List<Map<String, dynamic>> _asRows(Object? d) {
  final v = _unwrap(d);
  if (v is List) {
    return v
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);
  }
  // Objek tunggal -> satu baris (endpoint detail yang membalas objek).
  if (v is Map) return [Map<String, dynamic>.from(v)];
  return const <Map<String, dynamic>>[];
}

class Api {
  Api();

  // ---------------- Auth ----------------

  /// SecurityController memakai @RequestParam -> WAJIB form-urlencoded.
  Future<({String token, String? authorization})> login(
      String host, String identity, String password, bool useV2) async {
    final res = await post(
        useV2 ? Cfg.loginV2Path : Cfg.loginPath,
        RequestOpts(
            form: {'email': identity, 'password': password},
            host: host,
            auth: false));
    final data = _asMap(res.data);
    final token = '${data['token'] ?? ''}';
    if (token.isEmpty) {
      throw ApiError('Login sukses tetapi tidak mengembalikan token.',
          status: res.status, body: res.data);
    }
    return (token: token, authorization: res.headers['authorization']);
  }

  /// Cek konektivitas tanpa token. Sengaja bukan /actuator/health (lambat,
  /// bisa 503 walau host hidup). 401/403/404/405 = host hidup.
  Future<({bool reachable, int status, int ms, String note})> ping(
      String host, bool useV2) async {
    final started = DateTime.now();
    ({bool reachable, int status, int ms, String note}) reachable(
        int status, String note) {
      return (
        reachable: true,
        status: status,
        ms: DateTime.now().difference(started).inMilliseconds,
        note: note,
      );
    }

    try {
      final res = await post(
          useV2 ? Cfg.loginV2Path : Cfg.loginPath,
          RequestOpts(
              form: {'email': '__akun_ping__', 'password': '__akun_ping__'},
              host: host,
              auth: false,
              timeoutMs: 8000));
      return reachable(res.status, 'Host hidup (endpoint login merespons).');
    } on ApiError catch (err) {
      if (err.status != 0 && !err.isProxyError) {
        if (err.status == 401) {
          return reachable(err.status,
              'Host hidup dan endpoint login merespons (401 untuk kredensial kosong).');
        }
        if (err.status == 403) {
          return reachable(
              err.status, 'Host hidup, path dilindungi autentikasi (403).');
        }
        return reachable(err.status, 'Host hidup (HTTP ${err.status}).');
      }
      rethrow;
    }
  }

  /// Health check sungguhan (lambat: DB + JMS). Hanya dari Pengaturan.
  Future<({int status, int ms, Object? data, bool down})> health(
      String host) async {
    final started = DateTime.now();
    final res = await get(
        Cfg.actuatorHealth, RequestOpts(host: host, timeoutMs: 60000));
    final data = _asMap(res.data);
    final status = '${data['status'] ?? ''}';
    return (
      status: res.status,
      ms: DateTime.now().difference(started).inMilliseconds,
      data: res.data,
      down: res.status >= 500 || (status.isNotEmpty && status != 'UP')
    );
  }

  /// GET /api/v1/akunkeuangan/test -> principal name (XML/text).
  Future<ApiResponse> whoami([RequestOpts? opts]) =>
      get(Cfg.akunTest, RequestOpts(raw: true));

  // ---------------- Akun ----------------

  Future<List<Map<String, dynamic>>> listAkun([RequestOpts? opts]) async {
    try {
      final res = await get(Cfg.akunList, opts);
      return _asRows(res.data).map(normalizeAccount).toList(growable: false);
    } on ApiError catch (err) {
      if (err.status == 500 && err.hint == null) {
        throw ApiError(err.message,
            status: err.status,
            body: err.body,
            url: err.url,
            method: err.method,
            headers: err.headers,
            hint: kNotes['akunList500']);
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> getAkun(String id, [RequestOpts? opts]) async {
    final d =
        _fetchOrNull(financeRecord((await get(Cfg.akunById(id), opts)).data));
    return d is Map ? normalizeAccount(Map<String, dynamic>.from(d)) : null;
  }

  Future<Map<String, dynamic>> freshAkun(String id,
          [RequestOpts? opts]) async =>
      normalizeAccount(await _freshRecord(Cfg.akunById(id), 'akun #$id', opts));

  Future<ApiResponse> createAkun(Map<String, dynamic> values,
          [RequestOpts? opts]) =>
      post(Cfg.akunList,
          RequestOpts(json: akunCreate(values), timeoutMs: Cfg.writeTimeoutMs));

  Future<ApiResponse> updateAkun(
          Map<String, dynamic> record, Map<String, dynamic> values,
          [RequestOpts? opts]) =>
      put(
          Cfg.akunList,
          RequestOpts(
              json: akunUpdate(record, values), timeoutMs: Cfg.writeTimeoutMs));

  // ---------------- Kategori ----------------

  Future<List<Map<String, dynamic>>> listKategori(String idAkun,
      [RequestOpts? opts]) async {
    final res =
        await get(Cfg.categoryList, RequestOpts(query: {'idAkun': idAkun}));
    return _asRows(res.data).map(normalizeCategory).toList(growable: false);
  }

  Future<Map<String, dynamic>?> getKategori(String idAkun, String idC,
      [RequestOpts? opts]) async {
    final res = await get(
        Cfg.categoryDetail, RequestOpts(query: {'idAkun': idAkun, 'idC': idC}));
    final d = _fetchOrNull(financeRecord(res.data));
    return d is Map ? normalizeCategory(Map<String, dynamic>.from(d)) : null;
  }

  Future<ApiResponse> createKategori(Map<String, dynamic> payload,
          [RequestOpts? opts]) =>
      post(Cfg.categoryBase, RequestOpts(json: payload));

  Future<ApiResponse> updateKategori(Map<String, dynamic> payload,
          [RequestOpts? opts]) =>
      put(Cfg.categoryBase, RequestOpts(json: payload));

  // ---------------- Transaksi ----------------

  Future<List<Map<String, dynamic>>> listTransaksi(String idAkun,
      [RequestOpts? opts]) async {
    final res =
        await get(Cfg.transaksiList, RequestOpts(query: {'idAkun': idAkun}));
    return _asRows(res.data).map(normalizeTransaction).toList(growable: false);
  }

  Future<Map<String, dynamic>> getTransaksi(String idAkun, String idTk,
      [RequestOpts? opts]) async {
    final res = await get(Cfg.transaksiDetail,
        RequestOpts(query: {'idAkun': idAkun, 'idTk': idTk}));
    return normalizeTransaction(_asMap(_unwrap(res.data)));
  }

  Future<ApiResponse> createTransaksi(Map<String, dynamic> payload,
          [RequestOpts? opts]) =>
      post(Cfg.transaksiBase,
          RequestOpts(json: payload, timeoutMs: Cfg.writeTimeoutMs));

  Future<ApiResponse> updateTransaksi(Map<String, dynamic> payload,
          [RequestOpts? opts]) =>
      put(Cfg.transaksiBase,
          RequestOpts(json: payload, timeoutMs: Cfg.writeTimeoutMs));

  // ---------------- User (v2) ----------------

  Future<List<Map<String, dynamic>>> listUsers([RequestOpts? opts]) async {
    final res = await get(Cfg.userList, opts);
    return _asRows(res.data).map(_normalizeUser).toList(growable: false);
  }

  /// Normalisasi baris user.
  ///
  /// GET /api/v2/user pada deployment ini membalas `id: null` dan `ident: 0`
  /// untuk SEMUA user; identitas aslinya hanya ada di
  /// `lifecycleEntity.identEntity`. Tanpa normalisasi ini, seluruh aksi user
  /// (detail, ubah, hapus) memakai id kosong dan header Daily Schedule tidak
  /// bisa dibuat.
  static Map<String, dynamic> _normalizeUser(Map<String, dynamic> row) =>
      normalizeUser(row);

  Future<Map<String, dynamic>?> getUser(String id, [RequestOpts? opts]) async {
    final d =
        _fetchOrNull(financeRecord((await get(Cfg.userById(id), opts)).data));
    return d is Map ? _normalizeUser(Map<String, dynamic>.from(d)) : null;
  }

  Future<Map<String, dynamic>> freshUser(String id,
          [RequestOpts? opts]) async =>
      _normalizeUser(await _freshRecord(Cfg.userById(id), 'user #$id', opts));

  Future<ApiResponse> createUser(Map<String, dynamic> values,
          [RequestOpts? opts]) =>
      post(Cfg.userList,
          RequestOpts(json: userCreate(values), timeoutMs: Cfg.writeTimeoutMs));

  /// updateUser MEMBAHUKA password lama - pemanggil wajib konfirmasi dulu.
  Future<ApiResponse> updateUser(
          Map<String, dynamic> record, Map<String, dynamic> values,
          [RequestOpts? opts]) =>
      put(
          Cfg.userList,
          RequestOpts(
              json: userUpdate(record, values), timeoutMs: Cfg.writeTimeoutMs));

  /// DELETE user: hanya revisi future-ready yang bisa dihapus; master selalu 500.
  /// Coba master dulu, lalu revisi yang menunjuk master itu.
  Future<ApiResponse> deleteUser(String id, [RequestOpts? opts]) async {
    final master =
        await freshUser(id, opts).catchError((_) => <String, dynamic>{});
    final candidates = <({String id, String label})>[];
    if (master.isNotEmpty) candidates.add((id: id, label: 'master #$id'));
    final rev = master['identRevision'];
    if (master.isNotEmpty && rev != null) {
      candidates.add((id: '$rev', label: 'revisi #$rev'));
    }
    if (candidates.isEmpty) {
      throw ApiError('Tidak ada data user untuk dihapus.', status: 404);
    }

    final errors = <String>[];
    for (final c in candidates) {
      final row = await getUser(c.id, opts).catchError((_) => null);
      if (row == null || row.isEmpty) {
        errors.add('${c.label}: tidak ada datanya');
        continue;
      }
      final revState = row['revisionState'];
      final ready = revState is Map &&
          (revState['ready'] == true ||
              '${revState['ready']}'.toLowerCase() == 'true');
      final effectiveFrom = row['revisionEffectiveFrom'];
      final isFutureReady =
          ready && (effectiveFrom == null || '$effectiveFrom'.isEmpty);
      if (!isFutureReady) {
        errors.add(
            '${c.label}: bukan future-ready revision (revisionState=${revState is Map ? revState['name'] : revState}, revisionEffectiveFrom=$effectiveFrom)');
        continue;
      }
      return del(Cfg.userById(c.id), opts);
    }
    throw ApiError(
      'Backend tidak mengizinkan penghapusan baris ini. '
      'UserPersister.deleteUsers() hanya menerima revisi berstatus Ready yang '
      'revisionEffectiveFrom-nya masih kosong - master selalu gagal. '
      'Hapus manual di database. Detail: ${errors.join(' | ')}',
      status: 500,
      body: errors,
    );
  }

  // ---------------- AI drawer (gateway di server UI) ----------------

  /// Padanan AiDrawer: POST <gateway>/chat dengan {target, token, question,
  /// history}. API key tidak pernah ada di client; token hanya diteruskan ke
  /// server UI milik user sendiri.
  Future<ApiResponse> aiConfig() async {
    final res = await get(
        '${Cfg.aiPrefix}/config',
        RequestOpts(
            host: SessionStore.instance.aiHost, auth: false, timeoutMs: 15000));
    return res;
  }

  Future<ApiResponse> aiChat({
    required String question,
    required List<Map<String, String>> history,
  }) {
    final session = SessionStore.instance;
    return post(
        '${Cfg.aiPrefix}/chat',
        RequestOpts(
            host: session.aiHost,
            auth: false,
            timeoutMs: 120000,
            json: {
              'target': session.host,
              'token': session.token,
              'question': question,
              'history': history,
            }));
  }
}

final api = Api();
