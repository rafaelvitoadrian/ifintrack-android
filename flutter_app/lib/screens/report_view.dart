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
import '../widgets/app_sheet.dart';
import '../widgets/balance_card.dart' show HeroAmount;
import '../widgets/brand.dart';
import '../widgets/category_selector.dart';
import '../widgets/common.dart';
import '../widgets/paged_rows.dart';
import '../widgets/report_charts.dart';
import 'trend_report.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  GateState _gate = const GateState(status: GateStatus.loading);
  ReportSource? _source;
  Object? _error;
  ReportRange _range = ReportRange(ReportPeriod.month, DateTime.now());
  ReportSummary? _summary;
  int _generation = 0;
  bool _trend = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool force = false}) async {
    if (force) AppStore.instance.refresh();
    final generation = ++_generation;
    setState(() => _error = null);
    try {
      final gate = await AppStore.instance.evaluateGate();
      if (!mounted || generation != _generation) return;
      setState(() => _gate = gate);
      if (gate.status != GateStatus.ready) return;
      final source = ApiReportSource('${gate.account!['id']}');
      setState(() => _source = source);
      final summary = await source.summary(_range);
      if (!mounted || generation != _generation) return;
      setState(() => _summary = summary);
    } catch (e) {
      if (mounted && generation == _generation) setState(() => _error = e);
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
        return _error == null
            ? const ScreenLoading(text: 'Memeriksa kantong…')
            : ErrorBlock(error: _error, onRetry: _load);
      return AccountGateView(
          gate: _gate,
          onResolved: _load,
          subtitle: 'Pilih kantong untuk melihat laporan keuangannya.');
    }
    final m = _summary;
    return RefreshIndicator(
        onRefresh: () => _load(force: true),
        child: ListView(padding: kScreenPadding, children: [
          PageHeader(
              title: 'Laporan keuangan',
              subtitle: '${_gate.account?['name'] ?? 'Kantong'}'),
          FilterChips(
              options: const {
                'summary': 'Ringkasan',
                'trend': 'Tren per bulan'
              },
              selected: _trend ? 'trend' : 'summary',
              onSelected: (v) => setState(() => _trend = v == 'trend')),
          const SizedBox(height: AppSpace.sm),
          if (_trend && _source != null)
            TrendReport(
                key: ObjectKey(_source),
                source: _source!,
                accountId: '${_gate.account!['id']}')
          else ...[
            ReportPeriodPicker(range: _range, onChanged: _change),
            const SizedBox(height: AppSpace.sm),
            if (_error != null)
              ErrorBlock(error: _error!, onRetry: () => _load(force: true))
            else if (m == null)
              const LoadingRows(label: 'Memuat laporan…'),
          ],
          if (m != null && !_trend) ...[
            HeroCard(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  HeroAmount(
                      label: 'Arus kas bersih · ${m.count} transaksi',
                      amount: m.net,
                      private: false),
                  const SizedBox(height: AppSpace.lg),
                  CashFlowFigures(
                      income: m.total(1), expense: m.total(2), onHero: true)
                ])),
            const SizedBox(height: AppSpace.lg),
            if (m.closing != null) ...[
              _Balances(summary: m),
              const SizedBox(height: AppSpace.lg)
            ],
            _DataNotes(summary: m),
            if (m.count == 0)
              const EmptyState(
                  icon: Icons.receipt_long_outlined,
                  text: 'Belum ada transaksi pada periode ini.',
                  hint: 'Pilih periode lain untuk melihat laporannya.')
            else ...[
              Panel(
                  title: 'Tren arus kas',
                  child: ReportTrend(buckets: m.buckets)),
              Panel(
                  title: 'Laporan kategori',
                  child: LayoutBuilder(builder: (context, bounds) {
                    final stacked = bounds.maxWidth < 460 ||
                        MediaQuery.textScalerOf(context).scale(1) > 1.3;
                    final parts = [
                      for (final type in [1, 2])
                        _CategoryOverview(
                            summary: m,
                            direction: type,
                            onTap: () => _details(type))
                    ];
                    return stacked
                        ? Column(children: [
                            parts[0],
                            const Divider(height: AppSpace.xxl),
                            parts[1]
                          ])
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                                Expanded(child: parts[0]),
                                const SizedBox(width: AppSpace.xxl),
                                Expanded(child: parts[1])
                              ]);
                  })),
            ],
          ]
        ]));
  }
}

/// Saldo di awal dan akhir periode. Transfer disebut karena mengubah saldo
/// tanpa muncul sebagai pemasukan atau pengeluaran.
class _Balances extends StatelessWidget {
  final ReportSummary summary;
  const _Balances({required this.summary});
  @override
  Widget build(BuildContext context) {
    final hidden = BalancePrivacy.hidden(context);
    String money(num? value) => hidden ? '••••••' : fmtMoney(value);
    final moved = summary.transfers;
    return AppCard(
        child: KvList(pairs: [
      ('Saldo awal', money(summary.opening)),
      if (moved != 0)
        (
          moved > 0 ? 'Masuk dari kantong lain' : 'Keluar ke kantong lain',
          money(moved.abs())
        ),
      ('Saldo akhir', money(summary.closing)),
    ]));
  }
}

class ReportPeriodPicker extends StatelessWidget {
  final ReportRange range;
  final ValueChanged<ReportRange> onChanged;
  const ReportPeriodPicker(
      {super.key, required this.range, required this.onChanged});
  Future<void> _select(BuildContext context) async {
    final selected = await showOptionSheet(context,
        title: 'Periode laporan',
        options: {
          for (final period in ReportPeriod.values)
            period: reportPeriodLabels[period]!
        },
        selected: range.period);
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
  Widget build(BuildContext context) {
    final fixed = range.period == ReportPeriod.all;
    return PeriodBar(
        label: range.label,
        onPick: () => _select(context),
        onPrevious: fixed ? null : () => onChanged(range.shifted(-1)),
        onNext: fixed ? null : () => onChanged(range.shifted(1)));
  }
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
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final income = direction == 1;
    final color = toneColor(context, income ? 'income' : 'expense');
    final total = summary.total(direction);
    final categories = summary.categoriesFor(direction);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(income ? 'Pemasukan' : 'Pengeluaran', style: text.titleSmall),
      const SizedBox(height: AppSpace.sm),
      if (categories.isEmpty)
        Text('Belum ada pada periode ini.', style: text.bodySmall)
      else ...[
        for (final category in categories.take(4))
          CategoryShareRow(
              name: category.name,
              value:
                  '${total > 0 ? (category.amount / total * 100).toStringAsFixed(0) : 0}%',
              share: total > 0 ? category.amount / total : 0,
              color: color),
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
                style: TextButton.styleFrom(
                    padding:
                        const EdgeInsetsDirectional.only(end: AppSpace.lg)),
                onPressed: onTap,
                child:
                    Text('Rincian ${income ? 'pemasukan' : 'pengeluaran'}'))),
      ]
    ]);
  }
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
    final color =
        toneColor(context, widget.direction == 1 ? 'income' : 'expense');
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
                child: ListView(padding: kScreenPadding, children: [
          ReportPeriodPicker(range: _range, onChanged: _change),
          const SizedBox(height: AppSpace.sm),
          if (_error != null)
            ErrorBlock(error: _error, onRetry: _load)
          else if (summary == null)
            const LoadingRows(label: 'Memuat laporan…')
          else ...[
            AppCard(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  Text('Total · ${widget.accountName}',
                      style: Theme.of(context).textTheme.bodySmall),
                  Text(fmtMoney(total, wrap: true),
                      style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: AppSpace.lg),
                  KvList(pairs: [
                    (
                      'Rata-rata per hari',
                      fmtMoney(summary.dailyAverage(widget.direction))
                    ),
                    ('Rata-rata 3 bulan sebelumnya', fmtMoney(average))
                  ]),
                  if (_range.period == ReportPeriod.month && average > 0) ...[
                    const SizedBox(height: AppSpace.md),
                    Text(
                        '${((total - average) / average * 100).abs().toStringAsFixed(1)}% ${total >= average ? 'di atas' : 'di bawah'} rata-rata tiga bulan sebelum ${month.month}/${month.year}.',
                        style: Theme.of(context).textTheme.bodySmall)
                  ]
                ])),
            const SizedBox(height: AppSpace.lg),
            _DataNotes(summary: summary),
            FilterChips(
                options: const {'rows': 'Rincian', 'trend': 'Tren'},
                selected: _trend ? 'trend' : 'rows',
                onSelected: (v) => setState(() => _trend = v == 'trend')),
            const SizedBox(height: 16),
            if (_trend)
              Panel(
                  title: 'Tren transaksi',
                  child: ReportTrend(
                      buckets: summary.buckets, direction: widget.direction))
            else if (widget.categoryKey == null) ...[
              // Satu kategori selalu 100%; donat baru berguna mulai dari dua.
              if (summary.categories.length > 1) ...[
                ReportDonut(
                    categories: summary.categories,
                    total: total,
                    label: 'Rincian kategori'),
                const SizedBox(height: AppSpace.lg)
              ],
              if (summary.categories.isNotEmpty)
                RowGroup(children: [
                  for (final entry in summary.categories.take(_shown).indexed)
                    _ReportCategoryRow(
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
                                    categoryName: entry.$2.name))))
                ]),
              if (summary.categories.length > _shown)
                OutlinedButton(
                    onPressed: () => setState(() => _shown += 30),
                    child: const Text('Tampilkan 30 kategori lagi'))
            ] else ...[
              Text('${summary.count} transaksi',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              const SizedBox(height: AppSpace.sm),
              PagedRows(
                  list: _rows,
                  loadingText: 'Memuat transaksi…',
                  noun: 'transaksi',
                  empty: const SizedBox.shrink(),
                  sectionOf: (i) => _rowDay(_rows.rows[i]),
                  builder: (i) => _ReportTransactionRow(
                      row: _rows.rows[i],
                      color: widget.direction == 1 ? color : null))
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

class _ReportCategoryRow extends StatelessWidget {
  final ReportCategory category;
  final num total;
  final int direction;
  final Color color;
  final VoidCallback onTap;
  const _ReportCategoryRow(
      {required this.category,
      required this.total,
      required this.direction,
      required this.color,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final share = total > 0 ? category.amount / total : 0.0;
    return AppRow(
      onTap: onTap,
      leading: MenuIcon(
          icon: categoryIcon(category.name, income: direction == 1),
          color: color),
      title: category.name,
      subtitle: '${(share * 100).toStringAsFixed(1)}% dari total',
      value: fmtMoney(category.amount, wrap: true),
      below: ShareBar(share: share.toDouble(), color: color),
    );
  }
}

class _ReportTransactionRow extends StatelessWidget {
  final Map<String, dynamic> row;
  final Color? color;
  const _ReportTransactionRow({required this.row, required this.color});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = '${row['name'] ?? 'Transaksi'}';
    final description = visibleTransactionNote(row['description']).trim();
    return Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(name, style: text.titleSmall),
          const SizedBox(height: AppSpace.xs),
          Text(fmtMoney(toNum(row['nominal'])),
              style: text.titleLarge?.copyWith(
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()])),
          if (description.isNotEmpty && description != name) ...[
            const SizedBox(height: AppSpace.xs),
            Text(description, style: text.bodySmall)
          ]
        ]));
  }
}
