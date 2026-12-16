import 'package:flutter/material.dart';
import '../util/format.dart';
import '../util/transaction_filters.dart';

class TransactionPeriodPicker extends StatelessWidget {
  final TransactionPeriod period;
  final DateTime anchor;
  final DateTime? rangeEnd;
  final bool newestFirst;
  final void Function(TransactionPeriod, DateTime, DateTime?) onChanged;
  final ValueChanged<bool> onSort;
  const TransactionPeriodPicker(
      {super.key,
      required this.period,
      required this.anchor,
      this.rangeEnd,
      required this.newestFirst,
      required this.onChanged,
      required this.onSort});

  static const labels = {
    TransactionPeriod.all: 'Semua waktu',
    TransactionPeriod.day: 'Harian',
    TransactionPeriod.week: 'Mingguan',
    TransactionPeriod.month: 'Bulanan',
    TransactionPeriod.year: 'Tahunan',
    TransactionPeriod.range: 'Rentang tanggal',
  };

  Future<void> _pick(BuildContext context, TransactionPeriod next) async {
    if (next == TransactionPeriod.range) {
      final picked = await showDateRangePicker(
          context: context,
          firstDate: DateTime(2000),
          lastDate: DateTime(2100, 12, 31),
          initialDateRange:
              DateTimeRange(start: anchor, end: rangeEnd ?? anchor),
          helpText: 'Pilih rentang transaksi',
          saveText: 'Terapkan');
      if (picked != null) onChanged(next, picked.start, picked.end);
    } else if (next == TransactionPeriod.month ||
        next == TransactionPeriod.year) {
      var year = anchor.year;
      var month = anchor.month;
      final picked = await showDialog<DateTime>(
          context: context,
          builder: (context) => StatefulBuilder(
              builder: (context, setState) => AlertDialog(
                    title: Text(next == TransactionPeriod.month
                        ? 'Pilih bulan'
                        : 'Pilih tahun'),
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      DropdownButtonFormField<int>(
                          initialValue: year,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Tahun'),
                          items: [
                            for (var y = 2000; y <= 2100; y++)
                              DropdownMenuItem(value: y, child: Text('$y'))
                          ],
                          onChanged: (v) => setState(() => year = v!)),
                      if (next == TransactionPeriod.month) ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<int>(
                            initialValue: month,
                            isExpanded: true,
                            decoration:
                                const InputDecoration(labelText: 'Bulan'),
                            items: [
                              for (var m = 1; m <= 12; m++)
                                DropdownMenuItem(
                                    value: m,
                                    child: Text(fmtDate(
                                            DateTime(2026, m).toIso8601String())
                                        .split(' ')[1]))
                            ],
                            onChanged: (v) => setState(() => month = v!)),
                      ],
                    ]),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Batal')),
                      FilledButton(
                          onPressed: () =>
                              Navigator.pop(context, DateTime(year, month)),
                          child: const Text('Terapkan'))
                    ],
                  )));
      if (picked != null) onChanged(next, picked, null);
    } else {
      final picked = await showDatePicker(
          context: context,
          initialDate: anchor,
          firstDate: DateTime(2000),
          lastDate: DateTime(2100, 12, 31),
          helpText: 'Pilih tanggal transaksi');
      if (picked != null) onChanged(next, picked, null);
    }
  }

  void _shift(int direction) {
    final date = switch (period) {
      TransactionPeriod.month =>
        DateTime(anchor.year, anchor.month + direction),
      TransactionPeriod.year => DateTime(anchor.year + direction, anchor.month),
      TransactionPeriod.week =>
        DateTime(anchor.year, anchor.month, anchor.day + 7 * direction),
      _ => DateTime(anchor.year, anchor.month, anchor.day + direction),
    };
    if (date.year >= 2000 && date.year <= 2100) onChanged(period, date, null);
  }

  @override
  Widget build(BuildContext context) {
    final bounds = periodBounds(period, anchor, rangeEnd: rangeEnd);
    final start = fmtDate(bounds.start.toIso8601String());
    final end =
        fmtDate(bounds.end.subtract(const Duration(days: 1)).toIso8601String());
    final label = switch (period) {
      TransactionPeriod.month => start.substring(3),
      TransactionPeriod.year => '${anchor.year}',
      TransactionPeriod.week || TransactionPeriod.range => '$start – $end',
      _ => start,
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 6, runSpacing: 2, children: [
        for (final entry in labels.entries)
          ChoiceChip(
              label: Text(entry.value),
              selected: period == entry.key,
              onSelected: (_) {
                if (entry.key == TransactionPeriod.range) {
                  _pick(context, entry.key);
                } else {
                  onChanged(entry.key, anchor, null);
                }
              })
      ]),
      if (period != TransactionPeriod.all)
        Row(children: [
          if (period != TransactionPeriod.range)
            IconButton(
                tooltip: 'Periode sebelumnya',
                onPressed: () => _shift(-1),
                icon: const Icon(Icons.chevron_left_rounded)),
          Expanded(
              child: TextButton.icon(
                  onPressed: () => _pick(context, period),
                  icon: const Icon(Icons.calendar_month_rounded, size: 18),
                  label: Text(label, textAlign: TextAlign.center))),
          if (period != TransactionPeriod.range)
            IconButton(
                tooltip: 'Periode berikutnya',
                onPressed: () => _shift(1),
                icon: const Icon(Icons.chevron_right_rounded)),
        ]),
      Align(
          alignment: Alignment.centerRight,
          child: PopupMenuButton<bool>(
            tooltip: 'Urutan waktu',
            initialValue: newestFirst,
            onSelected: onSort,
            itemBuilder: (_) => [
              CheckedPopupMenuItem(
                  value: true,
                  checked: newestFirst,
                  child: const Text('Terbaru dahulu')),
              CheckedPopupMenuItem(
                  value: false,
                  checked: !newestFirst,
                  child: const Text('Terlama dahulu'))
            ],
            child: Padding(
                padding:
                    const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.sort_rounded, size: 18),
                  const SizedBox(width: 8),
                  Flexible(
                      child: Text(
                          newestFirst ? 'Terbaru dahulu' : 'Terlama dahulu'))
                ])),
          )),
    ]);
  }
}
