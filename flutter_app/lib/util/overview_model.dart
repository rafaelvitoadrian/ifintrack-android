import 'columnar.dart' show toNum;
import 'format.dart' show dateOnly, parseDate;
import 'report_model.dart';

/// Satu hari pada tren bulan berjalan. [total] null untuk hari yang belum tiba.
class TrendPoint {
  final DateTime date;
  final num? total;
  final num average;
  const TrendPoint(this.date, this.total, this.average);
}

/// Pengeluaran satu periode dibanding hari yang sama pada periode sebelumnya.
class SpendingPeriod {
  final DateTime from, to, previousFrom, previousTo;
  final num expense, previous;
  final List<ReportCategory> categories;
  const SpendingPeriod(this.from, this.to, this.previousFrom, this.previousTo,
      this.expense, this.previous, this.categories);

  /// Persen perubahan; null bila sebelumnya tidak ada pengeluaran.
  num? get change =>
      previous > 0 ? (expense - previous) / previous * 100 : null;
}

DateTime _day(DateTime date, [int days = 0]) =>
    DateTime(date.year, date.month, date.day + days);
DateTime _month(DateTime date, [int months = 0]) =>
    DateTime(date.year, date.month + months);

/// Isi beranda: tren bulan ini terhadap rata-rata tiga bulan sebelumnya, dan
/// pengeluaran minggu serta bulan ini. Aturannya sama dengan web.
class OverviewModel {
  final DateTime date;

  /// Per arah: 1 pemasukan, 2 pengeluaran.
  final Map<int, List<TrendPoint>> trend;
  final SpendingPeriod week, month;
  const OverviewModel._(this.date, this.trend, this.week, this.month);

  factory OverviewModel(
      DateTime today,
      Map<String, ({num income, num expense})> daily,
      List<ReportCategory> weekCategories,
      List<ReportCategory> monthCategories) {
    final date = _day(today);
    num on(DateTime day, int direction) {
      final row = daily[dateOnly(day.toIso8601String())];
      return (direction == 1 ? row?.income : row?.expense) ?? 0;
    }

    num sum(DateTime from, DateTime to, int direction) {
      num result = 0;
      for (var day = from; !day.isAfter(to); day = _day(day, 1)) {
        result += on(day, direction);
      }
      return result;
    }

    final start = _month(date);
    final days = _day(_month(date, 1), -1).day;
    List<TrendPoint> line(int direction) {
      final running = [0 as num, 0 as num, 0 as num, 0 as num];
      return [
        for (var day = 1; day <= days; day++)
          () {
            for (var back = 0; back < 4; back++) {
              final other = _month(date, -back);
              final same = DateTime(other.year, other.month, day);
              // Tanggal 31 tidak ada di setiap bulan.
              if (same.month == other.month)
                running[back] += on(same, direction);
            }
            return TrendPoint(
                DateTime(start.year, start.month, day),
                day <= date.day ? running[0] : null,
                // Bulan yang lebih panjang berakhir setelah hari terakhir ini.
                (day == days
                        ? sum(_month(date, -3), _day(start, -1), direction)
                        : running[1] + running[2] + running[3]) /
                    3);
          }()
      ];
    }

    SpendingPeriod compare(
        DateTime from, DateTime before, List<ReportCategory> categories) {
      final sameDay = _day(before, calendarDays(from, date));
      final last = _day(from, -1);
      final until = sameDay.isAfter(last) ? last : sameDay;
      return SpendingPeriod(
          from,
          date,
          before,
          until,
          sum(from, date, 2),
          sum(before, until, 2),
          categories.where((row) => row.direction == 2).toList()
            ..sort((a, b) => b.amount.compareTo(a.amount)));
    }

    final monday = _day(date, 1 - date.weekday);
    return OverviewModel._(
        date,
        {
          for (final direction in const [1, 2]) direction: line(direction)
        },
        compare(monday, _day(monday, -7), weekCategories),
        compare(start, _month(date, -1), monthCategories));
  }

  /// Isi `data` dari endpoint ringkasan beranda.
  factory OverviewModel.fromJson(Map<String, dynamic> data) {
    List<ReportCategory> categories(String key) => [
          for (final row in ((data[key] as Map)['categories'] as List? ?? [])
              .whereType<Map>())
            ReportCategory.fromJson(row)
        ];
    return OverviewModel(
        parseDate(data['date'])!,
        {
          for (final row in (data['daily'] as List).whereType<Map>())
            '${row['date']}': (
              income: toNum(row['income']) ?? 0,
              expense: toNum(row['expense']) ?? 0
            )
        },
        categories('week'),
        categories('month'));
  }

  /// Hitungan di perangkat untuk server tanpa endpoint ringkasan.
  factory OverviewModel.local(ReportDataset data, DateTime today) {
    final daily = <String, ({num income, num expense})>{};
    final from = _month(today, -3);
    for (final entry in data.entries) {
      final date = entry.date;
      if (date == null || date.isBefore(from) || _day(date).isAfter(today)) {
        continue;
      }
      final key = dateOnly(date.toIso8601String());
      final old = daily[key] ?? (income: 0, expense: 0);
      daily[key] = entry.direction == 1
          ? (income: old.income + entry.amount, expense: old.expense)
          : (income: old.income, expense: old.expense + entry.amount);
    }
    List<ReportCategory> categories(DateTime from) => data
        .summarize(ReportRange(ReportPeriod.custom, from, today))
        .categories;
    return OverviewModel(
        today,
        daily,
        categories(_day(today, 1 - today.weekday)),
        categories(_month(today)));
  }

  TrendPoint _now(int direction) => trend[direction]![date.day - 1];
  num total(int direction) => _now(direction).total ?? 0;
  num average(int direction) => _now(direction).average;
  num get net => total(1) - total(2);
  bool get empty => trend.values.every(
      (line) => line.every((p) => (p.total ?? 0) == 0 && p.average == 0));
}
