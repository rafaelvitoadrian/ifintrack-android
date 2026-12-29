import 'package:flutter/material.dart';
import '../theme.dart';
import '../util/format.dart';
import '../util/transaction_filters.dart';

import 'app_sheet.dart';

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
                          style: Theme.of(context).textTheme.bodyMedium,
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
                            style: Theme.of(context).textTheme.bodyMedium,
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
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Flexible(
            child: TextButton.icon(
                style: TextButton.styleFrom(
                    padding:
                        const EdgeInsetsDirectional.only(end: AppSpace.lg)),
                onPressed: () => _choose(context),
                icon: const Icon(Icons.date_range_rounded, size: AppSpace.xl),
                label: Text(labels[period]!))),
        Flexible(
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
          child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.swap_vert_rounded, size: AppSpace.xl, color: muted),
                const SizedBox(width: AppSpace.xs),
                Flexible(
                    child: Text(
                        newestFirst ? 'Terbaru dahulu' : 'Terlama dahulu',
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium
                            ?.copyWith(color: muted)))
              ])),
        )),
      ]),
      if (period != TransactionPeriod.all)
        PeriodBar(
            label: label,
            onPick: () => _pick(context, period),
            onPrevious:
                period == TransactionPeriod.range ? null : () => _shift(-1),
            onNext: period == TransactionPeriod.range ? null : () => _shift(1))
    ]);
  }

  Future<void> _choose(BuildContext context) async {
    final next = await showOptionSheet(context,
        title: 'Periode transaksi', options: labels, selected: period);
    if (next == null || !context.mounted) return;
    if (next == TransactionPeriod.range) {
      await _pick(context, next);
    } else {
      onChanged(next, anchor, null);
    }
  }
}
