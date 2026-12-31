import 'columnar.dart' show toNum;
import 'format.dart';
import 'report_model.dart' show calendarDays;

const budgetPeriods = {
  'month': (label: 'Bulanan', now: 'Bulan ini', end: 'akhir bulan'),
  'week': (label: 'Mingguan', now: 'Minggu ini', end: 'akhir minggu'),
};

/// Satu anggaran beserta pemakaiannya pada periode berjalan.
class Budget {
  /// Sebelum tiga hari, satu belanja saja sudah menentukan seluruh perkiraan.
  static const _settledDays = 3;

  final int id;
  final int? categoryId;
  final String name, period;
  final DateTime? from, to;
  final int daysLeft;
  final num amount, spent, remaining, projected, recommendedDaily;

  Budget.fromJson(Map<String, dynamic> row)
      : id = toNum(row['id'])!.toInt(),
        categoryId = toNum(row['category_id'])?.toInt(),
        name = '${row['category_name'] ?? 'Semua pengeluaran'}',
        period = row['period'] == 'week' ? 'week' : 'month',
        from = parseDate(row['date_from']),
        to = parseDate(row['date_to']),
        daysLeft = toNum(row['days_left'])?.toInt() ?? 0,
        amount = toNum(row['amount']) ?? 0,
        spent = toNum(row['spent']) ?? 0,
        remaining = toNum(row['remaining']) ?? 0,
        projected = toNum(row['projected']) ?? 0,
        recommendedDaily = toNum(row['recommended_daily']) ?? 0;

  double get used => amount > 0 ? spent / amount : 0;

  /// Keadaan anggaran dalam kata, sehingga tidak bergantung pada warna.
  ({String tone, String text}) get status {
    final end = budgetPeriods[period]!.end;
    if (remaining < 0) {
      return (tone: 'expense', text: 'Lewat ${fmtMoney(-remaining)} dari batas.');
    }
    if (remaining == 0) {
      return (tone: 'warn', text: 'Batas sudah terpakai semua.');
    }
    final left = 'Sisa ${fmtMoney(remaining)}';
    final elapsed = from == null || to == null
        ? 0
        : calendarDays(from!, to!) + 1 - daysLeft + 1;
    if (elapsed >= _settledDays && projected > amount) {
      return (
        tone: 'warn',
        text: '$left. Dengan pola ini, pengeluaran sampai $end sekitar '
            '${fmtMoney(projected)}.'
      );
    }
    return (
      tone: used >= .8 ? 'warn' : 'income',
      text: daysLeft > 1
          ? '$left, sekitar ${fmtMoney(recommendedDaily)} per hari sampai $end.'
          : '$left untuk hari ini.'
    );
  }
}
