import 'dart:math' as math;

import 'columnar.dart' show toNum;
import 'format.dart';
import 'transaction_filters.dart' show transactionDate;

enum ReportPeriod { day, week, month, quarter, year, all, custom }

const reportPeriodLabels = {
  ReportPeriod.day: 'Harian',
  ReportPeriod.week: 'Mingguan',
  ReportPeriod.month: 'Bulanan',
  ReportPeriod.quarter: 'Kuartalan',
  ReportPeriod.year: 'Tahunan',
  ReportPeriod.all: 'Semua waktu',
  ReportPeriod.custom: 'Rentang tanggal',
};

class ReportRange {
  final ReportPeriod period;
  final DateTime anchor;
  final DateTime? customEnd;
  const ReportRange(this.period, this.anchor, [this.customEnd]);

  DateTime? get start {
    final day = DateTime(anchor.year, anchor.month, anchor.day);
    return switch (period) {
      ReportPeriod.day || ReportPeriod.custom => day,
      ReportPeriod.week =>
        DateTime(day.year, day.month, day.day - day.weekday + 1),
      ReportPeriod.month => DateTime(day.year, day.month),
      ReportPeriod.quarter =>
        DateTime(day.year, ((day.month - 1) ~/ 3) * 3 + 1),
      ReportPeriod.year => DateTime(day.year),
      ReportPeriod.all => null,
    };
  }

  /// Exclusive end: a custom range includes every instant on its final day.
  DateTime? get end {
    final first = start;
    if (first == null) return null;
    final last = customEnd ?? anchor;
    return switch (period) {
      ReportPeriod.day => DateTime(first.year, first.month, first.day + 1),
      ReportPeriod.week => DateTime(first.year, first.month, first.day + 7),
      ReportPeriod.month => DateTime(first.year, first.month + 1),
      ReportPeriod.quarter => DateTime(first.year, first.month + 3),
      ReportPeriod.year => DateTime(first.year + 1),
      ReportPeriod.custom => DateTime(last.year, last.month, last.day + 1),
      ReportPeriod.all => null,
    };
  }

  /// Bulan pertama rentang; rata-rata pembanding memakai 3 bulan sebelumnya.
  DateTime get averageMonth {
    final first = start ?? DateTime.now();
    return DateTime(first.year, first.month);
  }

  bool contains(DateTime? date) {
    if (period == ReportPeriod.all) return true;
    return date != null && !date.isBefore(start!) && date.isBefore(end!);
  }

  ReportRange shifted(int step) {
    final first = start;
    if (first == null) return this;
    if (period == ReportPeriod.custom) {
      final days = calendarDays(first, end!);
      return ReportRange(
          period,
          DateTime(first.year, first.month, first.day + days * step),
          DateTime(end!.year, end!.month, end!.day - 1 + days * step));
    }
    final next = switch (period) {
      ReportPeriod.day => DateTime(first.year, first.month, first.day + step),
      ReportPeriod.week =>
        DateTime(first.year, first.month, first.day + 7 * step),
      ReportPeriod.month => DateTime(first.year, first.month + step),
      ReportPeriod.quarter => DateTime(first.year, first.month + 3 * step),
      ReportPeriod.year => DateTime(first.year + step),
      _ => first,
    };
    return ReportRange(period, next);
  }

  String get label {
    if (period == ReportPeriod.all) return 'Semua waktu';
    final first = fmtDate(start!.toIso8601String());
    final last =
        fmtDate(end!.subtract(const Duration(days: 1)).toIso8601String());
    return switch (period) {
      ReportPeriod.day => first,
      ReportPeriod.month => first.substring(3),
      ReportPeriod.quarter =>
        'Kuartal ${(anchor.month - 1) ~/ 3 + 1} · ${anchor.year}',
      ReportPeriod.year => '${anchor.year}',
      _ => '$first – $last',
    };
  }
}

int calendarDays(DateTime start, DateTime end) =>
    DateTime.utc(end.year, end.month, end.day)
        .difference(DateTime.utc(start.year, start.month, start.day))
        .inDays;

/// Awalan kunci kelompok transaksi tanpa kategori, diikuti arahnya.
const uncategorizedKey = 'uncategorized:';

class ReportEntry {
  final Map<String, dynamic> source;
  final DateTime? date;
  final num amount;
  final int direction;
  final String categoryKey;
  final String categoryName;
  final bool mismatch;
  const ReportEntry(this.source, this.date, this.amount, this.direction,
      this.categoryKey, this.categoryName, this.mismatch);
}

class ReportCategory {
  final String key;
  final String name;
  final int direction;
  final num amount;
  const ReportCategory(this.key, this.name, this.direction, this.amount);
  factory ReportCategory.fromJson(Map row) {
    final name = '${row['category_name'] ?? ''}'.trim();
    return ReportCategory(
        row['category_id'] == null
            ? '$uncategorizedKey${row['category_type']}'
            : '${row['category_id']}',
        name.isEmpty ? 'Tanpa kategori' : name,
        (toNum(row['category_type']) ?? 0).toInt(),
        toNum(row['amount']) ?? 0);
  }
}

class ReportBucket {
  final DateTime start;
  final String label;
  num income = 0;
  num expense = 0;

  /// Saldo di akhir titik ini, termasuk transfer; null bila tidak dikirim.
  num? balance;
  ReportBucket(this.start, this.label);
  num value(int direction) => direction == 1 ? income : expense;
}

/// Normalize once per data load, rather than parse every row during UI rebuilds.
class ReportDataset {
  final List<ReportEntry> entries;
  final int invalidRows;
  const ReportDataset._(this.entries, this.invalidRows);

  factory ReportDataset(List<Map<String, dynamic>> transactions,
      List<Map<String, dynamic>> categories) {
    final byId = {for (final c in categories) '${c['id']}': c};
    final reverse = <String, Map<String, dynamic>>{};
    final ambiguous = <String>{};
    for (final category in categories) {
      final linked = category['transactions'];
      if (linked is! List) continue;
      for (final transaction in linked) {
        final id = transaction is Map
            ? transaction['id'] ?? transaction['ident']
            : transaction;
        if (id == null) continue;
        final key = '$id';
        if (reverse[key] != null && reverse[key]!['id'] != category['id'])
          ambiguous.add(key);
        reverse[key] = category;
      }
    }
    final entries = <ReportEntry>[];
    var invalid = 0;
    for (final row in transactions) {
      // Uang yang pindah kantong bukan pemasukan atau pengeluaran.
      if (row['transfer'] is Map) continue;
      final type = toNum(row['jenis']);
      final amount = toNum(row['nominal']);
      if ((type != 1 && type != 2) ||
          amount == null ||
          !amount.isFinite ||
          amount < 0) {
        invalid++;
        continue;
      }
      final embedded = row['category'] is Map
          ? Map<String, dynamic>.from(row['category'] as Map)
          : null;
      final linked =
          ambiguous.contains('${row['id']}') ? null : reverse['${row['id']}'];
      final id = embedded?['id'] ?? row['categoryId'] ?? linked?['id'];
      final category = byId['$id'] ?? embedded ?? linked;
      final categoryType = toNum(category?['category_type']);
      // Preserve the web report contract: valid category_type is authoritative.
      final validCategory = categoryType == 1 || categoryType == 2;
      final direction = (validCategory ? categoryType! : type!).toInt();
      final key =
          id != null && '$id' != '0' ? '$id' : '$uncategorizedKey$direction';
      final name = '${category?['category_name'] ?? ''}'.trim();
      entries.add(ReportEntry(
          row,
          transactionDate(row),
          amount,
          direction,
          key,
          name.isEmpty ? 'Tanpa kategori' : name,
          validCategory && categoryType != type));
    }
    entries.sort((a, b) {
      if (a.date == null) return b.date == null ? 0 : 1;
      if (b.date == null) return -1;
      final order = b.date!.compareTo(a.date!);
      return order == 0
          ? '${b.source['id']}'.compareTo('${a.source['id']}')
          : order;
    });
    return ReportDataset._(List.unmodifiable(entries), invalid);
  }

  ReportSummary summarize(ReportRange range,
      {String? categoryKey, int? direction}) {
    final selected = entries
        .where((e) =>
            range.contains(e.date) &&
            (categoryKey == null || e.categoryKey == categoryKey) &&
            (direction == null || e.direction == direction))
        .toList(growable: false);
    num income = 0, expense = 0;
    var mismatches = 0, undated = 0;
    final groups = <String, List<ReportEntry>>{};
    DateTime? first, last;
    for (final e in selected) {
      if (e.direction == 1) {
        income += e.amount;
      } else {
        expense += e.amount;
      }
      if (e.mismatch) mismatches++;
      if (e.date == null) {
        undated++;
      } else {
        if (first == null || e.date!.isBefore(first)) first = e.date;
        if (last == null || e.date!.isAfter(last)) last = e.date;
      }
      groups.putIfAbsent('${e.direction}:${e.categoryKey}', () => []).add(e);
    }
    final categoryRows = groups.values
        .map((group) => ReportCategory(
            group.first.categoryKey,
            group.first.categoryName,
            group.first.direction,
            group.fold<num>(0, (sum, e) => sum + e.amount)))
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));
    final start = range.start ??
        (first == null ? null : DateTime(first.year, first.month, first.day));
    final end = range.end ??
        (last == null ? null : DateTime(last.year, last.month, last.day + 1));
    final days = start == null || end == null
        ? 0
        : math.max(0, calendarDays(start, end));
    final buckets = <ReportBucket>[];
    if (start != null && end != null && days > 0) {
      // At most 31 daily points or 120 monthly points. Long histories use years.
      final months = (end.year - start.year) * 12 + end.month - start.month;
      final yearly = months > 120;
      final daily = days <= 31;
      var cursor = daily
          ? start
          : (yearly ? DateTime(start.year) : DateTime(start.year, start.month));
      while (cursor.isBefore(end)) {
        final label = daily
            ? '${cursor.day}/${cursor.month}'
            : yearly
                ? '${cursor.year}'
                : fmtDate(cursor.toIso8601String()).substring(3);
        buckets.add(ReportBucket(cursor, label));
        cursor = daily
            ? DateTime(cursor.year, cursor.month, cursor.day + 1)
            : yearly
                ? DateTime(cursor.year + 1)
                : DateTime(cursor.year, cursor.month + 1);
      }
      for (final e in selected) {
        final d = e.date;
        if (d == null) continue;
        final index = daily
            ? calendarDays(start, d)
            : yearly
                ? d.year - start.year
                : (d.year - start.year) * 12 + d.month - start.month;
        if (index >= 0 && index < buckets.length) {
          if (e.direction == 1) {
            buckets[index].income += e.amount;
          } else {
            buckets[index].expense += e.amount;
          }
        }
      }
    }
    return ReportSummary(selected.length, categoryRows, buckets, income,
        expense, mismatches, undated, days, invalidRows, {
      for (final type in [1, 2])
        type: previousThreeMonthAverage(range, type, categoryKey: categoryKey)
    });
  }

  /// Three complete calendar months preceding the selected range, including
  /// zero-activity months. Independent of current-period filtering.
  num previousThreeMonthAverage(ReportRange range, int direction,
      {String? categoryKey}) {
    final end = range.averageMonth;
    final start = DateTime(end.year, end.month - 3);
    return entries
            .where((e) =>
                e.direction == direction &&
                e.date != null &&
                !e.date!.isBefore(start) &&
                e.date!.isBefore(end) &&
                (categoryKey == null || e.categoryKey == categoryKey))
            .fold<num>(0, (sum, e) => sum + e.amount) /
        3;
  }
}

class ReportSummary {
  final int count;
  final List<ReportCategory> categories;
  final List<ReportBucket> buckets;
  final num income;
  final num expense;
  final int mismatches;
  final int undated;
  final int calendarDayCount;
  final int invalidRows;

  /// Rata-rata bulanan 3 bulan sebelum rentang, per arah (1 masuk, 2 keluar).
  final Map<int, num> previousAverage;

  /// Saldo sebelum dan sesudah rentang; null bila server tidak mengirimnya.
  final num? opening, closing;

  /// Uang dari kantong lain dikurangi yang keluar ke kantong lain.
  final num transfers;
  const ReportSummary(
      this.count,
      this.categories,
      this.buckets,
      this.income,
      this.expense,
      this.mismatches,
      this.undated,
      this.calendarDayCount,
      this.invalidRows,
      this.previousAverage,
      [this.opening,
      this.closing,
      this.transfers = 0]);

  /// Isi `data` dari endpoint laporan; aturannya sama dengan [ReportDataset].
  factory ReportSummary.fromJson(Map<String, dynamic> data) {
    num amount(Object? value) => toNum(value) ?? 0;
    int count(String key) => amount(data[key]).toInt();
    List<Map> rows(String key) =>
        (data[key] as List? ?? []).whereType<Map>().toList();
    final average = data['previous_three_month_average'] as Map? ?? const {};
    return ReportSummary(
        count('count'),
        [
          for (final row in rows('categories'))
            ReportCategory.fromJson(row),
        ],
        [
          for (final row in rows('buckets'))
            if (parseDate(row['date']) case final date?)
              ReportBucket(
                  date,
                  switch (data['interval']) {
                    'day' => '${date.day}/${date.month}',
                    'year' => '${date.year}',
                    _ => fmtDate(date.toIso8601String()).substring(3),
                  })
                ..income = amount(row['income'])
                ..expense = amount(row['expense'])
                ..balance = toNum(row['balance']),
        ],
        amount(data['income']),
        amount(data['expense']),
        count('mismatched'),
        count('undated'),
        count('days'),
        count('invalid'),
        {1: amount(average['income']), 2: amount(average['expense'])},
        toNum(data['opening_balance']),
        toNum(data['closing_balance']),
        amount(data['transfer_net']));
  }
  ReportSummary withAverage(int direction, num average) => ReportSummary(
      count,
      categories,
      buckets,
      income,
      expense,
      mismatches,
      undated,
      calendarDayCount,
      invalidRows,
      {...previousAverage, direction: average},
      opening,
      closing,
      transfers);
  num get net => income - expense;

  /// Saldo pada akhir setiap titik grafik. Server yang tidak mengirimnya juga
  /// belum mengenal transfer, jadi cukup dihitung mundur dari saldo akhir.
  List<num> get balances {
    var balance = closing ?? 0;
    final result = <num>[];
    for (final bucket in buckets.reversed) {
      balance = bucket.balance ?? balance;
      result.add(balance);
      balance -= bucket.income - bucket.expense;
    }
    return result.reversed.toList();
  }

  num total(int direction) => direction == 1 ? income : expense;
  num dailyAverage(int direction) =>
      calendarDayCount > 0 ? total(direction) / calendarDayCount : 0;
  List<ReportCategory> categoriesFor(int direction) =>
      categories.where((c) => c.direction == direction).toList();
}
