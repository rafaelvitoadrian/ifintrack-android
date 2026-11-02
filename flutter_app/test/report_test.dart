import 'package:flutter_test/flutter_test.dart';
import 'package:akunkeuangan_mobile/util/report_model.dart';

Map<String, dynamic> transaction(int id, String date, num amount,
        {int type = 2, Object? category}) =>
    {
      'id': id,
      'transactionDate': date,
      'nominal': amount,
      'jenis': type,
      'category': category
    };

void main() {
  test('calendar periods cross year, leap day and inclusive custom end', () {
    final week = ReportRange(ReportPeriod.week, DateTime(2026, 1, 1));
    expect(week.start, DateTime(2025, 12, 29));
    expect(week.end, DateTime(2026, 1, 5));
    final february = ReportRange(ReportPeriod.month, DateTime(2024, 2, 29));
    expect(calendarDays(february.start!, february.end!), 29);
    expect(february.shifted(1).start, DateTime(2024, 3));
    final quarter = ReportRange(ReportPeriod.quarter, DateTime(2026, 12, 30));
    expect(quarter.start, DateTime(2026, 10));
    expect(quarter.end, DateTime(2027));
    final custom = ReportRange(
        ReportPeriod.custom, DateTime(2026, 10, 27), DateTime(2026, 10, 28));
    expect(custom.contains(DateTime(2026, 10, 28, 23, 59, 59)), isTrue);
    expect(custom.contains(DateTime(2026, 10, 29)), isFalse);
    expect(custom.shifted(-1).start, DateTime(2026, 10, 25));
  });
  test(
      'category direction follows web and category:null can resolve reverse links',
      () {
    final data = ReportDataset([
      transaction(1, '2026-10-28', 100, type: 1, category: {'id': 7}),
      transaction(2, '2026-10-28', 50),
    ], [
      {
        'id': 7,
        'category_name': 'Belanja',
        'category_type': 2,
        'transactions': [
          {'id': 2}
        ]
      }
    ]);
    final m =
        data.summarize(ReportRange(ReportPeriod.month, DateTime(2026, 10)));
    expect(m.income, 0);
    expect(m.expense, 150);
    expect(m.net, -150);
    expect(m.mismatches, 1);
    expect(m.categories.single.name, 'Belanja');
    expect(m.dailyAverage(2), closeTo(150 / 31, .001));
  });
  test('ambiguous category links stay uncategorized rather than misclassify',
      () {
    final data = ReportDataset([
      transaction(1, '2026-10-28', 10)
    ], [
      {
        'id': 7,
        'category_name': 'A',
        'transactions': [1]
      },
      {
        'id': 8,
        'category_name': 'B',
        'transactions': [1]
      },
    ]);
    expect(data.entries.single.categoryName, 'Tanpa kategori');
  });
  test('invalid rows excluded, undated rows only in all time', () {
    final data = ReportDataset([
      transaction(1, 'not-date', 10),
      transaction(2, '2026-10-28', -1),
      transaction(3, '2026-10-28', double.infinity),
      transaction(4, '2026-10-28', 20, type: 7),
    ], []);
    expect(data.invalidRows, 3);
    final all = data.summarize(ReportRange(ReportPeriod.all, DateTime(2026)));
    expect(all.expense, 10);
    expect(all.undated, 1);
    expect(all.buckets, isEmpty);
    expect(
        data.summarize(ReportRange(ReportPeriod.year, DateTime(2026))).expense,
        0);
  });
  test('previous average includes zero months and excludes selected month', () {
    final data = ReportDataset([
      transaction(1, '2026-07-01', 300),
      transaction(2, '2026-09-30', 600),
      transaction(3, '2026-10-01', 9999),
      transaction(4, '2026-06-30', 9000),
    ], []);
    final range = ReportRange(ReportPeriod.month, DateTime(2026, 10));
    expect(data.previousThreeMonthAverage(range, 2), 300);
    expect(data.summarize(range).expense, 9999);
  });
  test('trend fills zero dates, caps long histories, and totals equal report',
      () {
    final data = ReportDataset([
      transaction(1, '2026-10-01', 100, type: 1),
      transaction(2, '2026-10-31', 20),
      transaction(3, '2000-01-01', 5),
    ], []);
    final m =
        data.summarize(ReportRange(ReportPeriod.month, DateTime(2026, 10)));
    expect(m.buckets.length, 31);
    expect(m.buckets[1].expense, 0);
    expect(m.buckets.fold<num>(0, (s, b) => s + b.income), m.income);
    expect(m.buckets.fold<num>(0, (s, b) => s + b.expense), m.expense);
    expect(
        data
            .summarize(ReportRange(ReportPeriod.all, DateTime(2026)))
            .buckets
            .length,
        27);
  });
}
