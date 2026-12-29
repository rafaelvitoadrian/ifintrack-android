/// Adapter endpoint backend untuk mobile, mengikuti kontrak payload web React.
library;

import '../config.dart';
import '../util/columnar.dart' show toNum;
import '../util/finance_dto.dart';
import '../util/format.dart' show dateOnly;
import '../util/list_page.dart';
import '../util/transaction_filters.dart';
import 'api_error.dart';
import 'http_client.dart';
import 'payload.dart' show akunCreate, akunUpdate, userCreate, userUpdate;
import 'session_store.dart';

/// GET by-id dapat membalas body kosong untuk record yang tidak ditemukan.
Object? _fetchOrNull(Object? d) {
  if (d == null || d == '') return null;
  if (d is Map && d.isEmpty) return null;
  return d;
}

/// Revision dari daftar dapat basi; ambil detail terbaru sebelum update.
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

/// Deployment backend mengembalikan data langsung atau dibungkus field data.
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

/// Nilai kosong tidak ikut dikirim (lihat [buildUri]).
Map<String, String> _pageQuery(
        int page, int limit, Map<String, String> filters) =>
    {
      for (final entry in filters.entries) entry.key: entry.value.trim(),
      'page': '$page',
      'limit': '$limit',
    };

/// Batas akhir di aplikasi eksklusif, sedangkan `date_to` inklusif.
Map<String, String> _dateQuery(DateTime? start, DateTime? end) => {
      if (start != null) 'date_from': dateOnly(start.toIso8601String()),
      if (end != null)
        'date_to': dateOnly(
            DateTime(end.year, end.month, end.day - 1).toIso8601String()),
    };

class Api {
  Api();

  /// SecurityController menerima form-urlencoded melalui @RequestParam.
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

  /// `summary.saldo` adalah total seluruh kantong yang cocok, bukan halaman ini.
  Future<ListPage> pageAkun(
      {String search = '', int page = 1, int limit = pageSize}) async {
    final res = await get(Cfg.akunList,
        RequestOpts(query: _pageQuery(page, limit, {'search': search})));
    return ListPage.from(
        res.data, _asRows(res.data).map(normalizeAccount).toList(),
        page: page,
        limit: limit,
        matches: (row) => matchesSearch(
            search, [row['name'], row['accountNumber'], row['description']]),
        summarize: (rows) => {
              'saldo': rows.fold<num>(
                  0, (sum, row) => sum + (toNum(row['saldo']) ?? 0))
            });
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

  Future<List<Map<String, dynamic>>> listKategori(String idAkun,
      [RequestOpts? opts]) async {
    final res =
        await get(Cfg.categoryList, RequestOpts(query: {'idAkun': idAkun}));
    return _asRows(res.data).map(normalizeCategory).toList(growable: false);
  }

  /// [type] 1 pemasukan, 2 pengeluaran, kosong untuk semua.
  Future<ListPage> pageKategori(String idAkun,
      {String search = '',
      String type = '',
      int page = 1,
      int limit = pageSize}) async {
    final res = await get(
        Cfg.categoryList,
        RequestOpts(
            query: _pageQuery(page, limit,
                {'idAkun': idAkun, 'search': search, 'category_type': type})));
    return ListPage.from(
        res.data, _asRows(res.data).map(normalizeCategory).toList(),
        page: page,
        limit: limit,
        matches: (row) =>
            (type.isEmpty ||
                '${toNum(row['category_type'])?.toInt()}' == type) &&
            matchesSearch(search, [row['category_name']]));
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

  /// Semua transaksi yang cocok, tanpa pagination.
  Future<List<Map<String, dynamic>>> listTransaksi(String idAkun,
      {String jenis = '', DateTime? start, DateTime? end}) async {
    final res = await get(
        Cfg.transaksiList,
        RequestOpts(query: {
          'idAkun': idAkun,
          'jenis': jenis,
          ..._dateQuery(start, end),
        }));
    return _asRows(res.data).map(normalizeTransaction).toList(growable: false);
  }

  /// [end] eksklusif, seperti [periodBounds]. `summary` berisi total pemasukan
  /// dan pengeluaran semua transaksi yang cocok.
  Future<ListPage> pageTransaksi(String idAkun,
      {String search = '',
      String jenis = '',
      String categoryId = '',
      DateTime? start,
      DateTime? end,
      bool newestFirst = true,
      int page = 1,
      int limit = pageSize}) async {
    final res = await get(
        Cfg.transaksiList,
        RequestOpts(
            query: _pageQuery(page, limit, {
          'idAkun': idAkun,
          'search': search,
          'jenis': jenis,
          'category_id': categoryId,
          ..._dateQuery(start, end),
          'sort_order': newestFirst ? 'desc' : 'asc',
        })));
    return ListPage.from(
        res.data, _asRows(res.data).map(normalizeTransaction).toList(),
        page: page,
        limit: limit,
        matches: (row) {
          final category = row['category'];
          if (jenis.isNotEmpty && '${toNum(row['jenis'])?.toInt()}' != jenis) {
            return false;
          }
          if (categoryId.isNotEmpty &&
              (category is! Map || '${category['id']}' != categoryId))
            return false;
          if (start != null || end != null) {
            final date = transactionDate(row);
            if (date == null ||
                (start != null && date.isBefore(start)) ||
                (end != null && !date.isBefore(end))) return false;
          }
          return matchesSearch(search, [
            for (final field in const [
              'name',
              'description',
              'internalreference',
              'externalreference',
              'nominal'
            ])
              row[field],
            if (category is Map) category['category_name'],
          ]);
        },
        compare: (a, b) =>
            compareTransactionDates(a, b, newestFirst: newestFirst),
        summarize: (rows) {
          num total(int jenis) => rows
              .where((row) => toNum(row['jenis']) == jenis)
              .fold(0, (sum, row) => sum + (toNum(row['nominal']) ?? 0));
          return {'income': total(1), 'expense': total(2)};
        });
  }

  /// Total per kategori dan periode. Null bila server belum menyediakannya,
  /// sehingga laporan dihitung di perangkat.
  Future<Map<String, dynamic>?> report(String idAkun,
      {DateTime? start,
      DateTime? end,
      String jenis = '',
      String categoryId = ''}) async {
    try {
      final res = await get(
          Cfg.transaksiReport,
          RequestOpts(query: {
            'idAkun': idAkun,
            'jenis': jenis,
            'category_id': categoryId,
            ..._dateQuery(start, end),
          }));
      final data = _unwrap(res.data);
      return data is Map && data['buckets'] is List
          ? Map<String, dynamic>.from(data)
          : null;
    } on ApiError catch (e) {
      if (const [403, 404, 405].contains(e.status)) return null;
      rethrow;
    }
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

  Future<ListPage> pageUsers(
      {String search = '', int page = 1, int limit = pageSize}) async {
    final res = await get(Cfg.userList,
        RequestOpts(query: _pageQuery(page, limit, {'search': search})));
    return ListPage.from(
        res.data, _asRows(res.data).map(_normalizeUser).toList(),
        page: page,
        limit: limit,
        matches: (row) => matchesSearch(
            search, [row['name'], row['email'], row['username']]));
  }

  /// Sebagian respons menaruh ID user hanya pada lifecycleEntity.identEntity.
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

  /// Perubahan password memakai endpoint terpisah dan tidak ikut update profil.
  Future<ApiResponse> updateUser(
          Map<String, dynamic> record, Map<String, dynamic> values,
          [RequestOpts? opts]) =>
      put(
          Cfg.userList,
          RequestOpts(
              json: userUpdate(record, values), timeoutMs: Cfg.writeTimeoutMs));

  /// Jika master gagal dihapus, cari revisi future-ready yang menunjuk master itu.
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

  /// Public agent metadata never contains provider credentials.
  Future<ApiResponse> aiConfig() async {
    final res = await get(
        '${Cfg.aiPrefix}/config',
        RequestOpts(
            host: SessionStore.instance.aiHost, auth: false, timeoutMs: 15000));
    return res;
  }
}

final api = Api();
