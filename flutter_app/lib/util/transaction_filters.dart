import 'columnar.dart' show toNum;
import 'format.dart' show parseDate;

enum TransactionPeriod { all, day, week, month, year, range }

/// Local calendar boundaries; the end is exclusive, including all of the last day.
({DateTime start, DateTime end}) periodBounds(
    TransactionPeriod period, DateTime anchor,
    {DateTime? rangeEnd}) {
  final day = DateTime(anchor.year, anchor.month, anchor.day);
  switch (period) {
    case TransactionPeriod.week:
      final start = DateTime(day.year, day.month, day.day - day.weekday + 1);
      return (
        start: start,
        end: DateTime(start.year, start.month, start.day + 7)
      );
    case TransactionPeriod.month:
      return (
        start: DateTime(day.year, day.month),
        end: DateTime(day.year, day.month + 1)
      );
    case TransactionPeriod.year:
      return (start: DateTime(day.year), end: DateTime(day.year + 1));
    case TransactionPeriod.range:
      final last = rangeEnd ?? day;
      return (start: day, end: DateTime(last.year, last.month, last.day + 1));
    case TransactionPeriod.all:
    case TransactionPeriod.day:
      return (start: day, end: DateTime(day.year, day.month, day.day + 1));
  }
}

DateTime? transactionDate(Map<String, dynamic> row) {
  final value = row['transactionDate'];
  final iso = DateTime.tryParse('$value');
  return iso?.toLocal() ?? parseDate(value);
}

bool matchesPeriod(
    Map<String, dynamic> row, TransactionPeriod period, DateTime anchor,
    {DateTime? rangeEnd}) {
  if (period == TransactionPeriod.all) return true;
  final date = transactionDate(row);
  if (date == null) return false;
  final bounds = periodBounds(period, anchor, rangeEnd: rangeEnd);
  return !date.isBefore(bounds.start) && date.isBefore(bounds.end);
}

int compareTransactionDates(Map<String, dynamic> a, Map<String, dynamic> b,
    {bool newestFirst = true}) {
  final left = transactionDate(a), right = transactionDate(b);
  // Undated transactions remain at the bottom in either sort direction.
  if (left == null) return right == null ? 0 : 1;
  if (right == null) return -1;
  final order = left.compareTo(right);
  final stable = order != 0 ? order : '${a['id']}'.compareTo('${b['id']}');
  return newestFirst ? -stable : stable;
}

List<Map<String, dynamic>> categoriesForDirection(
        List<Map<String, dynamic>> categories, int direction) =>
    categories
        .where((category) => toNum(category['category_type']) == direction)
        .toList();

bool categoryMatchesDirection(
        List<Map<String, dynamic>> categories, Object? id, int direction) =>
    id == null ||
    categoriesForDirection(categories, direction)
        .any((category) => toNum(category['id']) == toNum(id));
