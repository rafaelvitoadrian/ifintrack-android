import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../service/report_source.dart';
import '../store/app_store.dart';
import '../service/diagnostics.dart' show visibleTransactionNote;
import '../theme.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart';
import '../util/list_page.dart';
import '../util/report_model.dart';
import '../util/transaction_filters.dart' show transactionDate;
import '../widgets/account_picker.dart';
import '../widgets/brand.dart';
import '../widgets/category_selector.dart';
import '../widgets/common.dart';
import '../widgets/paged_rows.dart';
import '../widgets/report_charts.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  GateState _gate = const GateState(status: GateStatus.loading);
  ReportSource? _source;
  Object? _error;
  bool _loading = false;
  ReportRange _range = ReportRange(ReportPeriod.month, DateTime.now());
  ReportSummary? _summary;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    if (force) AppStore.instance.refresh();
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final gate = await AppStore.instance.evaluateGate();
      if (!mounted || generation != _generation) return;
      setState(() => _gate = gate);
      if (gate.status != GateStatus.ready) return;
      final source = _source = ApiReportSource('${gate.account!['id']}');
      final summary = await source.summary(_range);
      if (!mounted || generation != _generation) return;
      setState(() => _summary = summary);
    } catch (e) {
      if (mounted && generation == _generation) setState(() => _error = e);
    } finally {
      if (mounted && generation == _generation)
        setState(() => _loading = false);
    }
  }

  /// Angka periode lama tidak ditampilkan di bawah label periode baru.
  void _change(ReportRange range) {
    _range = range;
    _summary = null;
    _load();
  }

  void _details(int direction) => Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => ReportDetailScreen(
              source: _source!,
              initialRange: _range,
              direction: direction,
              accountName: '${_gate.account?['name'] ?? 'Kantong'}')));
  @override
  Widget build(BuildContext context) {
    if (_gate.status != GateStatus.ready) {
      if (_gate.status == GateStatus.loading)
        return WithLoading(
            loading: true,
            error: _error,
            onRetry: _load,
            child: const SizedBox.shrink());
      return AccountGateView(
          gate: _gate,
          onResolved: _load,
          subtitle: 'Pilih kantong untuk melihat laporan keuangannya.');
    }
    final m = _summary;
    return RefreshIndicator(
        onRefresh: () => _load(force: true),
        child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              const PageHeader(
                  title: 'Laporan keuangan',
                  subtitle: 'Lihat pola uang masuk dan keluar.'),
              Text('${_gate.account?['name'] ?? 'Kantong'}',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              AppCard(
                  child: ReportPeriodPicker(range: _range, onChanged: _change)),
              const SizedBox(height: 16),
              if (_loading) const LinearProgressIndicator(),
              if (_error != null)
                ErrorBlock(error: _error!, onRetry: () => _load(force: true)),
              if (m != null) ...[
                HeroCard(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      const Text('Arus kas bersih',
                          style: TextStyle(
                              color: AppColors.heroMuted, fontSize: 12)),
                      const SizedBox(height: 8),
                      Text(fmtMoney(m.net, wrap: true),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              height: 1.2)),
                      const SizedBox(height: 20),
                      AdaptiveTiles(minWidth: 130, children: [
                        for (final type in [1, 2])
                          Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: .1),
                                  borderRadius: BorderRadius.circular(12)),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(children: [
                                      Icon(
                                        type == 1
                                            ? Icons.south_west_rounded
                                            : Icons.north_east_rounded,
                                        size: 16,
                                        color: AppColors.heroMuted,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                          child: Text(
                                              type == 1
                                                  ? 'Pemasukan'
                                                  : 'Pengeluaran',
                                              style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12)))
                                    ]),
                                    const SizedBox(height: 6),
                                    Text(fmtMoney(m.total(type), wrap: true),
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700)),
                                  ])),
                      ]),
                      const SizedBox(height: 14),
                      Text('${m.count} transaksi dalam periode ini',
                          style: const TextStyle(
                              color: AppColors.heroMuted, fontSize: 12)),
                    ])),
                const SizedBox(height: 20),
                _DataNotes(summary: m),
                Panel(
                    title: 'Tren arus kas',
                    subtitle: _range.label,
                    child: ReportTrend(buckets: m.buckets)),
                Panel(
                    title: 'Laporan kategori',
                    subtitle:
                        'Ketuk pemasukan atau pengeluaran untuk melihat rincian.',
                    child: LayoutBuilder(builder: (context, bounds) {
                      final stacked = bounds.maxWidth < 460 ||
                          MediaQuery.textScalerOf(context).scale(1) > 1.3;
                      final cards = [
                        for (final type in [1, 2])
                          _CategoryOverview(
                              summary: m,
                              direction: type,
                              onTap: () => _details(type))
                      ];
                      return stacked
                          ? Column(children: [
                              cards[0],
                              const Divider(height: 32),
                              cards[1]
                            ])
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                  Expanded(child: cards[0]),
                                  const SizedBox(width: 20),
                                  Expanded(child: cards[1])
                                ]);
                    })),
              ],
            ]));
  }
}

class ReportPeriodPicker extends StatelessWidget {
  final ReportRange range;
  final ValueChanged<ReportRange> onChanged;
  const ReportPeriodPicker(
      {super.key, required this.range, required this.onChanged});
  Future<void> _select(BuildContext context) async {
    final selected = await showModalBottomSheet<ReportPeriod>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (context) => ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .8),
            child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                children: [
                  Text('Pilih periode laporan',
                      style: Theme.of(context).textTheme.titleLarge),
                  for (final period in ReportPeriod.values)
                    ListTile(
                        leading: Icon(switch (period) {
                          ReportPeriod.all => Icons.all_inclusive_rounded,
                          ReportPeriod.custom => Icons.date_range_rounded,
                          _ => Icons.calendar_month_outlined
                        }),
                        title: Text(reportPeriodLabels[period]!),
                        trailing: range.period == period
                            ? const Icon(Icons.check_rounded)
                            : null,
                        onTap: () => Navigator.pop(context, period)),
                ])));
    if (selected == null || !context.mounted) return;
    if (selected == ReportPeriod.custom) {
      final dates = await showDateRangePicker(
          context: context,
          firstDate: DateTime(2000),
          lastDate: DateTime(2100, 12, 31),
          initialDateRange: range.start != null && range.start!.year >= 2000
              ? DateTimeRange(
                  start: range.start!,
                  end: range.end!.subtract(const Duration(days: 1)))
              : null);
      if (dates != null)
        onChanged(ReportRange(selected, dates.start, dates.end));
    } else {
      onChanged(ReportRange(selected, DateTime.now()));
    }
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OutlinedButton.icon(
            onPressed: () => _select(context),
            icon: const Icon(Icons.calendar_month_rounded),
            label: Text(reportPeriodLabels[range.period]!)),
        Row(children: [
          IconButton(
              tooltip: 'Periode sebelumnya',
              onPressed: range.period == ReportPeriod.all
                  ? null
                  : () => onChanged(range.shifted(-1)),
              icon: const Icon(Icons.chevron_left_rounded)),
          Expanded(
              child: Text(range.label,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleSmall)),
          IconButton(
              tooltip: 'Periode berikutnya',
              onPressed: range.period == ReportPeriod.all
                  ? null
                  : () => onChanged(range.shifted(1)),
              icon: const Icon(Icons.chevron_right_rounded)),
        ]),
        Wrap(spacing: 8, runSpacing: 4, children: [
          ActionChip(
              label: const Text('Bulan lalu'),
              onPressed: () => onChanged(ReportRange(ReportPeriod.month,
                  DateTime(DateTime.now().year, DateTime.now().month - 1)))),
          ActionChip(
              label: const Text('Bulan ini'),
              onPressed: () =>
                  onChanged(ReportRange(ReportPeriod.month, DateTime.now()))),
        ]),
      ]);
}

class _DataNotes extends StatelessWidget {
  final ReportSummary summary;
  const _DataNotes({required this.summary});
  @override
  Widget build(BuildContext context) => Column(children: [
        if (summary.mismatches > 0)
          Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Callout(
                  tone: 'warn',
                  text:
                      '${summary.mismatches} transaksi berbeda jenis dengan kategori. Pengelompokan mengikuti jenis kategori, sesuai laporan web.')),
        if (summary.undated > 0)
          Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Callout(
                  tone: 'warn',
                  text:
                      '${summary.undated} transaksi tanpa tanggal hanya disertakan pada Semua waktu; tidak dimasukkan ke grafik waktu.')),
        if (summary.invalidRows > 0)
          Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Callout(
                  tone: 'warn',
                  text:
                      '${summary.invalidRows} baris dengan nominal atau jenis tidak valid dikecualikan dari laporan.')),
      ]);
}

class _CategoryOverview extends StatelessWidget {
  final ReportSummary summary;
  final int direction;
  final VoidCallback onTap;
  const _CategoryOverview(
      {required this.summary, required this.direction, required this.onTap});
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OutlinedButton(
            onPressed: onTap,
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(direction == 1 ? 'Pemasukan' : 'Pengeluaran'),
                      Text(fmtMoney(summary.total(direction)),
                          style: TextStyle(
                              color: toneColor(context,
                                  direction == 1 ? 'income' : 'expense'))),
                    ]))),
        ReportDonut(
            categories: summary.categoriesFor(direction),
            total: summary.total(direction),
            label: direction == 1 ? 'Pemasukan' : 'Pengeluaran'),
        if (summary.categoriesFor(direction).isEmpty)
          const Text('Belum ada transaksi pada periode ini.',
              textAlign: TextAlign.center),
        for (final entry in summary.categoriesFor(direction).take(3).indexed)
          Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Icon(Icons.circle,
                        size: 9,
                        color:
                            reportCategoryColor(entry.$1, context: context))),
                const SizedBox(width: 8),
                Expanded(child: Text(entry.$2.name)),
                const SizedBox(width: 8),
                Text(
                    '${summary.total(direction) > 0 ? (entry.$2.amount / summary.total(direction) * 100).toStringAsFixed(0) : 0}%'),
              ])),
        TextButton.icon(
            onPressed: onTap,
            icon: const Icon(Icons.arrow_forward_rounded),
            label: const Text('Lihat semua kategori')),
      ]);
}

class ReportDetailScreen extends StatefulWidget {
  final ReportSource source;
  final ReportRange initialRange;
  final int direction;
  final String accountName;
  final String? categoryKey;
  final String? categoryName;
  const ReportDetailScreen(
      {super.key,
      required this.source,
      required this.initialRange,
      required this.direction,
      required this.accountName,
      this.categoryKey,
      this.categoryName});
  @override
  State<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends State<ReportDetailScreen> {
  late ReportRange _range = widget.initialRange;
  ReportSummary? _summary;
  Object? _error;
  int _generation = 0;
  bool _trend = false;
  int _shown = 30;
  late final _rows = PagedList((page) => widget.source.transactions(_range,
      direction: widget.direction,
      categoryKey: widget.categoryKey!,
      page: page))
    ..addListener(_changed);
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _rows.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _summary = null;
      _error = null;
    });
    if (widget.categoryKey != null) _rows.reload();
    try {
      final summary = await widget.source.summary(_range,
          direction: widget.direction, categoryKey: widget.categoryKey);
      if (mounted && generation == _generation)
        setState(() => _summary = summary);
    } on Object catch (e) {
      if (mounted && generation == _generation) setState(() => _error = e);
    }
  }

  void _change(ReportRange range) {
    _range = range;
    _shown = 30;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    final total = summary?.total(widget.direction) ?? 0;
    final average = summary?.previousAverage[widget.direction] ?? 0;
    final month = _range.averageMonth;
    final color = _reportAmountColor(context, widget.direction);
    return Scaffold(
        appBar: AppBar(
            toolbarHeight: math.max(
                56, MediaQuery.textScalerOf(context).scale(18) * 2.5 + 16),
            title: Text(
                widget.categoryName ??
                    (widget.direction == 1
                        ? 'Rincian pemasukan'
                        : 'Rincian pengeluaran'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis)),
        body: SafeArea(
            child: ContentWidth(
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    children: [
              Text(widget.accountName,
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              ReportPeriodPicker(range: _range, onChanged: _change),
              const SizedBox(height: 16),
              if (_error != null)
                ErrorBlock(error: _error, onRetry: _load)
              else if (summary == null)
                const LinearProgressIndicator()
              else ...[
                Wrap(spacing: 24, runSpacing: 12, children: [
                  _Metric(label: 'Total', value: fmtMoney(total), color: color),
                  _Metric(
                      label: 'Rata-rata per hari',
                      value: fmtMoney(summary.dailyAverage(widget.direction)),
                      color: color)
                ]),
                const SizedBox(height: 16),
                Panel(
                    title: 'Rata-rata 3 bulan sebelumnya',
                    subtitle:
                        'Tiga bulan kalender penuh sebelum bulan ${month.month}/${month.year}, termasuk bulan tanpa transaksi.',
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(fmtMoney(average),
                              style: Theme.of(context).textTheme.titleLarge),
                          const SizedBox(height: 8),
                          Text(_range.period == ReportPeriod.month &&
                                  average > 0
                              ? '${((total - average) / average * 100).abs().toStringAsFixed(1)}% ${total >= average ? 'di atas' : 'di bawah'} rata-rata bulanan sebelumnya'
                              : 'Pembanding ini berupa rata-rata bulanan; total mengikuti periode yang dipilih.')
                        ])),
                _DataNotes(summary: summary),
                Wrap(spacing: 8, children: [
                  ChoiceChip(
                      label: const Text('Rincian'),
                      selected: !_trend,
                      onSelected: (_) => setState(() => _trend = false)),
                  ChoiceChip(
                      label: const Text('Tren'),
                      selected: _trend,
                      onSelected: (_) => setState(() => _trend = true))
                ]),
                const SizedBox(height: 16),
                if (_trend)
                  Panel(
                      title: 'Tren transaksi',
                      child: ReportTrend(
                          buckets: summary.buckets,
                          direction: widget.direction))
                else if (widget.categoryKey == null) ...[
                  ReportDonut(
                      categories: summary.categories,
                      total: total,
                      label: 'Rincian kategori'),
                  const SizedBox(height: 12),
                  for (final entry in summary.categories.take(_shown).indexed)
                    _ReportCategoryTile(
                        category: entry.$2,
                        total: total,
                        direction: widget.direction,
                        color: reportCategoryColor(entry.$1 < 6 ? entry.$1 : 6,
                            context: context),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => ReportDetailScreen(
                                    source: widget.source,
                                    initialRange: _range,
                                    direction: widget.direction,
                                    accountName: widget.accountName,
                                    categoryKey: entry.$2.key,
                                    categoryName: entry.$2.name)))),
                  if (summary.categories.length > _shown)
                    OutlinedButton(
                        onPressed: () => setState(() => _shown += 30),
                        child: const Text('Tampilkan 30 kategori lagi'))
                ] else ...[
                  Text('${summary.count} transaksi',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text('Terbaru lebih dulu',
                      style: Theme.of(context).textTheme.bodySmall),
                  PagedRows(
                      list: _rows,
                      loadingText: 'Memuat transaksi…',
                      noun: 'transaksi',
                      empty: const SizedBox.shrink(),
                      builder: (i) {
                        final row = _rows.rows[i];
                        return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (i == 0 ||
                                  _rowDay(row) != _rowDay(_rows.rows[i - 1]))
                                Padding(
                                    padding: const EdgeInsets.only(
                                        top: 20, bottom: 10),
                                    child: Text(_rowDay(row),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall)),
                              _ReportTransactionCard(row: row, color: color)
                            ]);
                      })
                ],
                if (summary.count == 0)
                  const EmptyState(
                      icon: Icons.receipt_long_outlined,
                      text: 'Belum ada transaksi pada periode ini.')
              ]
            ]))));
  }
}

String _rowDay(Map<String, dynamic> row) {
  final date = transactionDate(row);
  return date == null ? 'Tanpa tanggal' : fmtDate(date.toIso8601String());
}

Color _reportAmountColor(BuildContext context, int direction) {
  final base = direction == 1 ? AppColors.income : AppColors.expense;
  return Color.lerp(
      base, isDarkMode(context) ? Colors.white : AppColors.textLight, .25)!;
}

class _ReportCategoryTile extends StatelessWidget {
  final ReportCategory category;
  final num total;
  final int direction;
  final Color color;
  final VoidCallback onTap;
  const _ReportCategoryTile(
      {required this.category,
      required this.total,
      required this.direction,
      required this.color,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final share = total > 0 ? category.amount / total : 0.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        padding: const EdgeInsets.all(16),
        onTap: onTap,
        child: Row(children: [
          MenuIcon(
              icon: categoryIcon(category.name, income: direction == 1),
              color: color),
          const SizedBox(width: 14),
          Expanded(
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(category.name, style: text.titleMedium),
              const SizedBox(height: 6),
              Text(fmtMoney(category.amount),
                  style: text.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()])),
              const SizedBox(height: 4),
              Text('${(share * 100).toStringAsFixed(1)}% dari total',
                  style: text.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface)),
            ],
          )),
          const SizedBox(width: 8),
          Icon(Icons.chevron_right_rounded,
              size: 20, color: Theme.of(context).colorScheme.onSurfaceVariant),
        ]),
      ),
    );
  }
}

class _ReportTransactionCard extends StatelessWidget {
  final Map<String, dynamic> row;
  final Color color;
  const _ReportTransactionCard({required this.row, required this.color});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = '${row['name'] ?? 'Transaksi'}';
    final description = visibleTransactionNote(row['description']).trim();
    return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(name, style: text.titleMedium?.copyWith(height: 1.45)),
                  const SizedBox(height: 8),
                  Text(fmtMoney(toNum(row['nominal'])),
                      style: text.titleLarge?.copyWith(
                          color: color,
                          height: 1.4,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                  if (description.isNotEmpty && description != name) ...[
                    const SizedBox(height: 8),
                    Text(description,
                        style: text.bodyMedium?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant))
                  ]
                ])));
  }
}

class _Metric extends StatelessWidget {
  final String label, value;
  final Color color;
  const _Metric(
      {required this.label, required this.value, required this.color});
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Text(value,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(color: color)),
      ]);
}
