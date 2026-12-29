import 'dart:async';

import 'package:flutter/foundation.dart';

import 'columnar.dart' show toNum;

typedef JsonRow = Map<String, dynamic>;

/// Ukuran halaman daftar; batas server 200.
const pageSize = 25;

/// Batas karakter parameter `search` di server.
const maxSearchLength = 200;

/// Satu halaman daftar. [total] dan [summary] mencakup semua baris yang cocok.
class ListPage {
  final List<JsonRow> rows;
  final int total;
  final JsonRow summary;
  const ListPage(this.rows, this.total, [this.summary = const {}]);

  /// Server yang mendukung pagination membalas `pagination`. Server lama
  /// mengabaikan parameternya dan mengirim semua data, sehingga penyaringan,
  /// pengurutan, dan total dihitung di perangkat dengan aturan yang sama.
  factory ListPage.from(
    Object? body,
    List<JsonRow> all, {
    required int page,
    int limit = pageSize,
    required bool Function(JsonRow row) matches,
    int Function(JsonRow a, JsonRow b)? compare,
    JsonRow Function(List<JsonRow> rows)? summarize,
  }) {
    if (body is Map && body['pagination'] is Map) {
      final summary = body['summary'];
      return ListPage(
          all,
          toNum((body['pagination'] as Map)['total'])?.toInt() ?? all.length,
          summary is Map ? JsonRow.from(summary) : const {});
    }
    final rows = all.where(matches).toList();
    if (compare != null) rows.sort(compare);
    return ListPage(rows.skip((page - 1) * limit).take(limit).toList(),
        rows.length, summarize?.call(rows) ?? const {});
  }
}

/// Pencocokan `search` untuk server lama; tidak membedakan huruf besar/kecil.
bool matchesSearch(String search, Iterable<Object?> values) {
  final query = search.trim().toLowerCase();
  return query.isEmpty ||
      values.any((value) => '${value ?? ''}'.toLowerCase().contains(query));
}

/// Daftar bertahap: muat ulang, muat lagi, dan jeda pencarian. Respons dari
/// filter sebelumnya dibuang agar tidak menimpa hasil yang lebih baru.
class PagedList extends ChangeNotifier {
  PagedList(this._fetch);
  final Future<ListPage> Function(int page) _fetch;

  List<JsonRow> rows = const [];
  int total = 0;
  JsonRow summary = const {};
  bool loading = false, loadingMore = false, loaded = false;
  Object? error, moreError;
  int _page = 0, _generation = 0;
  bool _hasMore = false, _disposed = false;
  Timer? _debounce;

  bool get hasMore => _hasMore;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> reload() async {
    _debounce?.cancel();
    final generation = ++_generation;
    loading = true;
    loadingMore = false;
    error = moreError = null;
    _notify();
    try {
      final result = await _fetch(1);
      if (generation != _generation) return;
      rows = result.rows;
      total = result.total;
      summary = result.summary;
      _page = 1;
      _hasMore = rows.length < total;
      loaded = true;
    } on Object catch (e) {
      if (generation != _generation) return;
      error = e;
    }
    loading = false;
    _notify();
  }

  /// Satu permintaan setelah pengguna berhenti mengetik; pencarian yang
  /// dihapus langsung menampilkan semua data lagi.
  void searchChanged(String query) {
    _debounce?.cancel();
    if (query.trim().isEmpty) {
      reload();
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), reload);
  }

  Future<void> loadMore() async {
    if (loading || loadingMore || !_hasMore) return;
    final generation = _generation;
    loadingMore = true;
    moreError = null;
    _notify();
    try {
      final result = await _fetch(_page + 1);
      if (generation != _generation) return;
      _page++;
      // Data baru menggeser halaman; baris yang sudah tampil tidak diulang.
      final known = {for (final row in rows) '${row['id']}'};
      rows = [
        ...rows,
        for (final row in result.rows)
          if (row['id'] == null || known.add('${row['id']}')) row,
      ];
      total = result.total;
      summary = result.summary;
      _hasMore = result.rows.isNotEmpty && _page * pageSize < total;
    } on Object catch (e) {
      if (generation != _generation) return;
      moreError = e;
    }
    loadingMore = false;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _debounce?.cancel();
    super.dispose();
  }
}
