import 'package:flutter/material.dart';

import '../service/report_source.dart';
import '../store/app_store.dart';
import '../theme.dart';
import '../util/format.dart';
import '../util/report_model.dart';
import '../util/transaction_filters.dart';
import '../widgets/app_sheet.dart';
import '../widgets/common.dart';
import '../widgets/trend_charts.dart';

enum _Measure {
  expense('Pengeluaran', 2),
  income('Pemasukan', 1),
  net('Selisih', null),
  balance('Saldo', null);

  final String label;
  final int? direction;
  const _Measure(this.label, this.direction);
}

/// Satu ukuran per bulan, sampai bulan berjalan.
class TrendReport extends StatefulWidget {
  final ReportSource source;
  final String accountId;
  const TrendReport({super.key, required this.source, required this.accountId});
  @override
  State<TrendReport> createState() => _TrendReportState();
}

class _TrendReportState extends State<TrendReport> {
  static const _ranges = [3, 6, 12, 24];
  _Measure _measure = _Measure.expense;
  int _months = 6;
  String _category = '';
  List<Map<String, dynamic>> _categories = const [];
  ReportSummary? _summary;
  Object? _error;
  int _generation = 0;
  int? _selected;

  @override
  void initState() {
    super.initState();
    _load();
    AppStore.instance.loadKategori(widget.accountId).then((rows) {
      if (mounted) setState(() => _categories = rows);
    }, onError: (_) {
      /* saringan kategori cukup disembunyikan */
    });
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _summary = null;
      _error = null;
      _selected = null;
    });
    final now = DateTime.now();
    try {
      final summary = await widget.source.summary(
          ReportRange(
              ReportPeriod.custom,
              DateTime(now.year, now.month - _months + 1),
              DateTime(now.year, now.month + 1, 0)),
          direction: _category.isEmpty ? null : _measure.direction,
          categoryKey: _category.isEmpty ? null : _category);
      if (mounted && generation == _generation) {
        setState(() => _summary = summary);
      }
    } on Object catch (e) {
      if (mounted && generation == _generation) setState(() => _error = e);
    }
  }

  void _change(_Measure measure) {
    final reload = _category.isNotEmpty;
    setState(() {
      _measure = measure;
      _category = '';
    });
    if (reload) _load();
  }

  Map<String, String> get _options => {
        '': 'Semua kategori',
        if (_measure.direction case final direction?)
          for (final row in categoriesForDirection(_categories, direction))
            '${row['id']}': '${row['category_name']}'
      };

  Widget _picker(IconData icon, String label, VoidCallback onPressed) =>
      TextButton.icon(
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          onPressed: onPressed,
          icon: Icon(icon, size: AppSpace.xl),
          label: Text(label));

  Future<void> _pickRange() async {
    final next = await showOptionSheet(context,
        title: 'Rentang tren',
        options: {for (final count in _ranges) '$count': '$count bulan'},
        selected: '$_months');
    if (next == null || next == '$_months' || !mounted) return;
    _months = int.parse(next);
    _load();
  }

  Future<void> _pickCategory() async {
    final next = await showOptionSheet(context,
        title: 'Kategori ${_measure.label.toLowerCase()}',
        options: _options,
        selected: _category);
    if (next == null || next == _category || !mounted) return;
    _category = next;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilterChips(
          options: {for (final m in _Measure.values) m.name: m.label},
          selected: _measure.name,
          onSelected: (v) => _change(_Measure.values.byName(v))),
      Wrap(
          spacing: AppSpace.lg,
          alignment: WrapAlignment.spaceBetween,
          children: [
            _picker(Icons.calendar_month_rounded, '$_months bulan', _pickRange),
            if (_measure.direction != null && _options.length > 1)
              _picker(Icons.category_outlined,
                  _options[_category] ?? 'Semua kategori', _pickCategory)
          ]),
      if (_error != null)
        ErrorBlock(error: _error, onRetry: _load)
      else if (summary == null)
        const LoadingRows(label: 'Memuat tren…')
      else if (_measure == _Measure.balance && summary.closing == null)
        const Callout(
            tone: 'info',
            text: 'Server ini belum mengirim saldo per bulan. '
                'Perbarui backend untuk melihat tren saldo.')
      else
        ..._chart(context, summary)
    ]);
  }

  List<Widget> _chart(BuildContext context, ReportSummary summary) {
    final buckets = summary.buckets;
    final balances = _measure == _Measure.balance ? summary.balances : null;
    final values = [
      for (final (i, bucket) in buckets.indexed)
        switch (_measure) {
          _Measure.expense => bucket.expense,
          _Measure.income => bucket.income,
          _Measure.net => bucket.income - bucket.expense,
          _Measure.balance => balances![i],
        }
    ];
    if (values.isEmpty || values.every((v) => v == 0)) {
      return const [
        EmptyState(
            icon: Icons.show_chart_rounded,
            text: 'Belum ada data pada rentang ini.',
            hint: 'Pilih rentang atau kategori lain.')
      ];
    }
    final hidden =
        _measure == _Measure.balance && BalancePrivacy.hidden(context);
    String money(num value) => hidden ? '••••••' : fmtMoney(value, wrap: true);
    final average = _measure.direction == null
        ? null
        : values.fold<num>(0, (a, b) => a + b) / values.length;
    final text = Theme.of(context).textTheme;
    final color = switch (_measure) {
      _Measure.expense => toneColor(context, 'expense'),
      _Measure.balance => toneColor(context, 'primary'),
      _ => toneColor(context, 'income'),
    };
    String month(int i) => fmtDate(buckets[i].start.toIso8601String()).substring(3);
    String change(int i) {
      final gap = values[i] - values[i - 1];
      return gap == 0
          ? 'Sama dengan bulan sebelumnya'
          : '${gap > 0 ? 'Naik' : 'Turun'} ${money(gap.abs())} dari bulan sebelumnya';
    }

    final selected = _selected ?? values.length - 1;
    return [
      AppCard(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
            Text('${_measure.label}, ${month(selected)}', style: text.bodySmall),
            Text(money(values[selected]),
                style: text.headlineSmall?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()])),
            const SizedBox(height: AppSpace.md),
            if (hidden)
              Text('Tampilkan saldo di Beranda untuk melihat grafiknya.',
                  style: text.bodySmall)
            else
              MonthBars(
                  bars: [
                    for (final (i, value) in values.indexed)
                      (label: month(i).substring(0, 3), value: value)
                  ],
                  selected: selected,
                  onSelected: (i) => setState(() => _selected = i),
                  positive: color,
                  negative: toneColor(context, 'expense'),
                  average: average,
                  semantics: '${_measure.label} per bulan dari ${month(0)} '
                      'sampai ${month(values.length - 1)}. '
                      'Angkanya ada di daftar di bawah.'),
            if (average != null) ...[
              const SizedBox(height: AppSpace.sm),
              LineLegend(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  label: 'Rata-rata ${fmtMoney(average)} per bulan',
                  dashed: true)
            ]
          ])),
      const SizedBox(height: AppSpace.lg),
      RowGroup(children: [
        for (var i = values.length - 1; i >= 0; i--)
          AppRow(
              title: month(i),
              subtitle: i == 0 ? null : change(i),
              value: money(values[i]))
      ])
    ];
  }
}
