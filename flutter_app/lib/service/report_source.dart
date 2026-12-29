import '../store/app_store.dart';
import '../util/list_page.dart';
import '../util/report_model.dart';
import 'api.dart';

/// Angka dan rincian transaksi untuk layar laporan.
abstract class ReportSource {
  Future<ReportSummary> summary(ReportRange range,
      {int? direction, String? categoryKey});
  Future<ListPage> transactions(ReportRange range,
      {required int direction, required String categoryKey, int page = 1});
}

/// Hitungan di perangkat dari daftar transaksi lengkap.
class LocalReportSource implements ReportSource {
  final ReportDataset data;
  const LocalReportSource(this.data);

  @override
  Future<ReportSummary> summary(ReportRange range,
          {int? direction, String? categoryKey}) async =>
      data.summarize(range, direction: direction, categoryKey: categoryKey);

  @override
  Future<ListPage> transactions(ReportRange range,
      {required int direction,
      required String categoryKey,
      int page = 1}) async {
    final rows = [
      for (final entry in data.entries)
        if (range.contains(entry.date) &&
            entry.direction == direction &&
            entry.categoryKey == categoryKey)
          entry.source
    ];
    return ListPage(
        rows.skip((page - 1) * pageSize).take(pageSize).toList(), rows.length);
  }
}

/// Endpoint laporan. Server yang belum memilikinya memakai hitungan lokal.
class ApiReportSource implements ReportSource {
  final String accountId;
  LocalReportSource? _local;
  String _uncategorizedFor = '';
  Future<LocalReportSource>? _uncategorizedRows;
  ApiReportSource(this.accountId);

  Future<LocalReportSource> _loadLocal() async {
    final rows = await Future.wait([
      AppStore.instance.loadTransaksi(accountId),
      AppStore.instance.loadKategori(accountId),
    ]);
    return _local = LocalReportSource(ReportDataset(rows[0], rows[1]));
  }

  /// API tidak punya filter "tanpa kategori", jadi hanya transaksi searah pada
  /// rentang ini yang diambil, sekali, lalu disaring di perangkat.
  Future<LocalReportSource> _uncategorized(ReportRange range, int direction) {
    final key = '$direction ${range.start} ${range.end}';
    if (_uncategorizedFor != key) {
      _uncategorizedFor = key;
      _uncategorizedRows = api
          .listTransaksi(accountId,
              jenis: '$direction', start: range.start, end: range.end)
          .then((rows) => LocalReportSource(ReportDataset([
                for (final row in rows)
                  if (row['category'] is! Map) row
              ], const [])))
          .onError((Object error, stack) {
        _uncategorizedFor = '';
        return Future.error(error, stack);
      });
    }
    return _uncategorizedRows!;
  }

  @override
  Future<ReportSummary> summary(ReportRange range,
      {int? direction, String? categoryKey}) async {
    final uncategorized = categoryKey?.startsWith(uncategorizedKey) ?? false;
    if (_local == null) {
      final data = await api.report(accountId,
          start: range.start,
          end: range.end,
          jenis: direction == null ? '' : '$direction',
          categoryId: uncategorized ? '' : categoryKey ?? '');
      if (data != null) {
        if (!uncategorized) return ReportSummary.fromJson(data);
        num average = 0;
        for (final row in (data['categories'] as List).whereType<Map>()) {
          if (row['category_id'] == null) {
            average =
                num.tryParse('${row['previous_three_month_average']}') ?? 0;
          }
        }
        return (await (await _uncategorized(range, direction!))
                .summary(range, direction: direction))
            .withAverage(direction, average);
      }
      await _loadLocal();
    }
    return _local!
        .summary(range, direction: direction, categoryKey: categoryKey);
  }

  @override
  Future<ListPage> transactions(ReportRange range,
      {required int direction,
      required String categoryKey,
      int page = 1}) async {
    if (_local != null || categoryKey.startsWith(uncategorizedKey)) {
      return (_local ?? await _uncategorized(range, direction)).transactions(
          range,
          direction: direction,
          categoryKey: categoryKey,
          page: page);
    }
    return api.pageTransaksi(accountId,
        categoryId: categoryKey,
        start: range.start,
        end: range.end,
        page: page);
  }
}
