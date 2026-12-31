import 'package:flutter/material.dart';

import 'package:flutter/services.dart' show HapticFeedback;

import '../service/access_store.dart';
import '../service/api.dart';
import '../service/report_source.dart';
import '../store/app_store.dart';
import '../theme.dart';
import '../util/budget.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart';
import '../util/list_page.dart';
import '../util/overview_model.dart';
import '../util/report_model.dart';
import '../widgets/account_picker.dart';
import '../widgets/app_sheet.dart';
import '../widgets/balance_card.dart';
import '../widgets/budget_tile.dart';
import '../widgets/common.dart';
import '../widgets/quick_entry_sheet.dart';
import '../widgets/transfer_sheet.dart';
import '../widgets/trend_charts.dart';
import 'report_view.dart' show ReportDetailScreen;
import 'transaksi_screen.dart';

class DashboardScreen extends StatefulWidget {
  final VoidCallback? onViewTransactions;
  final VoidCallback? onViewAccounts;
  final VoidCallback? onViewReport;
  final VoidCallback? onViewBudgets;
  const DashboardScreen(
      {super.key,
      this.onViewTransactions,
      this.onViewAccounts,
      this.onViewReport,
      this.onViewBudgets});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  GateState _gate = const GateState(status: GateStatus.loading);
  ListPage? _recent;
  OverviewModel? _overview;
  List<Budget> _budgets = const [];
  bool _loading = false, _opening = false;
  Object? _error;
  @override
  void initState() {
    super.initState();
    _evaluate();
  }

  Future<void> _evaluate() async {
    setState(() => _gate = const GateState(status: GateStatus.loading));
    final gate = await AppStore.instance.evaluateGate();
    if (!mounted) return;
    setState(() => _gate = gate);
    if (gate.status == GateStatus.ready && gate.account != null)
      await _load(gate.account!);
  }

  /// Server tanpa ringkasan beranda: dihitung dari seluruh transaksi.
  Future<OverviewModel> _overviewOf(String id, DateTime today) async {
    final overview = await api.overview(id, today);
    if (overview != null) return overview;
    final rows = await Future.wait([
      AppStore.instance.loadTransaksi(id),
      AppStore.instance.loadKategori(id),
    ]);
    return OverviewModel.local(ReportDataset(rows[0], rows[1]), today);
  }

  Future<void> _load(Map<String, dynamic> account) async {
    final id = '${account['id']}';
    final today = DateUtils.dateOnly(DateTime.now());
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object?>([
        api.pageTransaksi(id, limit: 4),
        _overviewOf(id, today),
        // Beranda tetap berguna tanpa anggaran; halamannya menjelaskan galatnya.
        api.budgets(id, today).catchError((_) => null),
      ]);
      if (!mounted) return;
      setState(() {
        _recent = results[0] as ListPage;
        _overview = results[1] as OverviewModel;
        _budgets = [...?results[2] as List<Budget>?]
          ..sort((a, b) => b.used.compareTo(a.used));
        _loading = false;
      });
      AppStore.instance.prefetchKategori(id);
    } on Object catch (e) {
      if (mounted)
        setState(() {
          _error = e;
          _loading = false;
        });
    }
  }

  /// Baca ulang saldo dan transaksi tanpa menutup layar dengan indikator.
  Future<void> _refreshAfterSave() async {
    final gate = await AppStore.instance.evaluateGate();
    if (!mounted) return;
    if (gate.status == GateStatus.ready) setState(() => _gate = gate);
    final account = _gate.account;
    if (account != null) await _load(account);
  }

  Future<void> _create() async {
    final account = _gate.account;
    if (account == null || _opening) return;
    _opening = true;
    final categories = await AppStore.instance
        .loadKategori('${account['id']}')
        .catchError((_) => <Map<String, dynamic>>[]);
    _opening = false;
    if (!mounted) return;
    await showAppSheet<bool>(
        context,
        (_) => TransactionEditorSheet(
            akunId: account['id'],
            kategori: categories,
            defaultJenis: 2,
            onSaved: () async {
              AppStore.instance.invalidateData('${account['id']}');
              await _refreshAfterSave();
            }));
  }

  /// Transfer dan catat dengan AI membuka lembarnya sendiri.
  Future<void> _record(Future<bool> Function() open) async {
    if (_opening) return;
    _opening = true;
    try {
      if (await open() && mounted) await _refreshAfterSave();
    } finally {
      _opening = false;
    }
  }

  void _openCategory(ReportCategory category, ReportPeriod period) =>
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => ReportDetailScreen(
                  source: ApiReportSource('${_gate.account!['id']}'),
                  initialRange: ReportRange(period, _overview!.date),
                  direction: 2,
                  accountName: '${_gate.account!['name'] ?? 'Kantong'}',
                  categoryKey: category.key,
                  categoryName: category.name)));

  @override
  Widget build(BuildContext context) {
    if (_gate.status == GateStatus.loading) {
      return const ScreenLoading(text: 'Memeriksa kantong…');
    }
    if (_gate.status != GateStatus.ready)
      return AccountGateView(gate: _gate, onResolved: _evaluate);
    final account = _gate.account!;
    final recent = _recent?.rows ?? [];
    final overview = _overview;
    final hidden = BalancePrivacy.hidden(context);
    final store = AppStore.instance;
    final accounts = store.accounts;
    // Server lama tidak menjumlahkan saldo semua kantong.
    final all = store.totalBalance != null && store.accountsTotal > 1;
    final canCreate = AccessStore.instance.can('transaksi', 'initiate') &&
        !_loading &&
        _error == null;
    return RefreshIndicator(
        onRefresh: () async {
          AppStore.instance.refresh();
          await _evaluate();
        },
        child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: kScreenPadding,
            children: [
              BalanceCard(
                  label: all
                      ? 'Total saldo ${store.accountsTotal} kantong'
                      : 'Saldo ${account['name'] ?? 'kantong aktif'}',
                  amount: all ? store.totalBalance : account['saldo'],
                  onCreate: canCreate ? _create : null,
                  onQuickEntry: canCreate && canQuickEntry
                      ? () => _record(() => showQuickEntrySheet(context, account))
                      : null,
                  onTransfer: canCreate && canTransfer
                      ? () => _record(() => showTransferSheet(context))
                      : null),
              if (accounts.length > 1 && widget.onViewAccounts != null) ...[
                const SizedBox(height: AppSpace.xl),
                SectionHeader(
                    title: 'Kantong saya',
                    actionLabel: 'Semua (${store.accountsTotal})',
                    onAction: widget.onViewAccounts),
                const SizedBox(height: AppSpace.sm),
                RowGroup(children: [
                  for (final pocket in accounts.take(3))
                    AppRow(
                        leading: Icon(
                            pocket['id'] == account['id']
                                ? Icons.check_circle_rounded
                                : Icons.account_balance_wallet_outlined,
                            semanticLabel: pocket['id'] == account['id']
                                ? 'Kantong aktif'
                                : null,
                            color: Theme.of(context).colorScheme.primary),
                        title: '${pocket['name'] ?? 'Kantong'}',
                        value: hidden
                            ? '••••••'
                            : fmtMoney(pocket['saldo'], wrap: true),
                        valueSemantics: hidden ? 'Saldo disembunyikan' : null,
                        onTap: () async {
                          final id = toNum(pocket['id'])?.toInt();
                          if (id != null && pocket['id'] != account['id']) {
                            HapticFeedback.selectionClick();
                            AppStore.instance.setActiveAccount(id);
                            await _evaluate();
                          }
                        })
                ])
              ],
              const SizedBox(height: AppSpace.xl),
              WithLoading(
                  loading: _loading,
                  error: _error,
                  onRetry: () => _load(account),
                  text: 'Memuat ringkasan…',
                  child: overview == null
                      ? const SizedBox.shrink()
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                              SectionHeader(
                                  title: 'Laporan bulan ini',
                                  actionLabel: widget.onViewReport == null
                                      ? null
                                      : 'Laporan',
                                  onAction: widget.onViewReport),
                              const SizedBox(height: AppSpace.sm),
                              _MonthCard(model: overview),
                              const SizedBox(height: AppSpace.xl),
                              const SectionHeader(title: 'Pengeluaran teratas'),
                              const SizedBox(height: AppSpace.sm),
                              _SpendingCard(
                                  model: overview, onOpen: _openCategory),
                              if (_budgets.isNotEmpty) ...[
                                const SizedBox(height: AppSpace.xl),
                                SectionHeader(
                                    title: 'Anggaran',
                                    actionLabel: widget.onViewBudgets == null
                                        ? null
                                        : 'Semua',
                                    onAction: widget.onViewBudgets),
                                const SizedBox(height: AppSpace.sm),
                                RowGroup(children: [
                                  for (final budget in _budgets.take(3))
                                    BudgetTile(
                                        budget: budget,
                                        showPeriod: true,
                                        onTap: widget.onViewBudgets)
                                ])
                              ],
                              const SizedBox(height: AppSpace.xl),
                              SectionHeader(
                                  title: 'Transaksi terbaru',
                                  actionLabel: widget.onViewTransactions == null
                                      ? null
                                      : 'Riwayat',
                                  onAction: widget.onViewTransactions),
                              const SizedBox(height: AppSpace.sm),
                              if (recent.isEmpty)
                                EmptyState(
                                    text: 'Belum ada transaksi di kantong ini.',
                                    hint: canCreate
                                        ? 'Pilih Catat kas untuk menambahkan yang pertama.'
                                        : null)
                              else
                                RowGroup(children: [
                                  for (final row in recent)
                                    TransactionTile(
                                        row: row,
                                        onTap: widget.onViewTransactions)
                                ])
                            ]))
            ]));
  }
}

/// Jumlah berjalan bulan ini terhadap rata-rata tiga bulan sebelumnya.
class _MonthCard extends StatefulWidget {
  final OverviewModel model;
  const _MonthCard({required this.model});
  @override
  State<_MonthCard> createState() => _MonthCardState();
}

class _MonthCardState extends State<_MonthCard> {
  int _direction = 2;

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    final text = Theme.of(context).textTheme;
    final name = _direction == 1 ? 'Pemasukan' : 'Pengeluaran';
    final average = model.average(_direction);
    final gap = model.total(_direction) - average;
    final until = 'sampai tanggal ${model.date.day}';
    return AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (direction, label) in const [
          (2, 'Pengeluaran'),
          (1, 'Pemasukan')
        ])
          Expanded(
              child: _FigureTab(
                  label: label,
                  amount: model.total(direction),
                  selected: _direction == direction,
                  color: toneColor(
                      context, direction == 1 ? 'income' : 'expense'),
                  onTap: () => setState(() => _direction = direction)))
      ]),
      const SizedBox(height: AppSpace.md),
      if (model.empty)
        Text(
            'Tren muncul setelah ada transaksi bulan ini atau tiga bulan '
            'terakhir.',
            style: text.bodySmall)
      else ...[
        Text(
            average > 0
                ? gap.round() == 0
                    ? 'Sama dengan rata-rata 3 bulan $until.'
                    : '${fmtMoney(gap.abs())} ${gap > 0 ? 'di atas' : 'di bawah'} '
                        'rata-rata 3 bulan $until.'
                : 'Belum ada ${name.toLowerCase()} pada tiga bulan sebelumnya '
                    'untuk dibandingkan.',
            style: text.bodyMedium),
        const SizedBox(height: AppSpace.md),
        MonthTrend(
            points: model.trend[_direction]!,
            label: name,
            color:
                toneColor(context, _direction == 1 ? 'income' : 'expense'))
      ]
    ]));
  }
}

/// Angka yang sekaligus memilih garis pada grafik di bawahnya.
class _FigureTab extends StatelessWidget {
  final String label;
  final num amount;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  const _FigureTab(
      {required this.label,
      required this.amount,
      required this.selected,
      required this.color,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Semantics(
        button: true,
        selected: selected,
        child: InkWell(
            onTap: () {
              if (!selected) HapticFeedback.selectionClick();
              onTap();
            },
            child: AnimatedContainer(
                duration: AppMotion.reduced(context)
                    ? Duration.zero
                    : AppMotion.quick,
                padding: const EdgeInsets.only(
                    right: AppSpace.sm, bottom: AppSpace.sm),
                decoration: BoxDecoration(
                    border: Border(
                        bottom: BorderSide(
                            width: 2,
                            color: selected ? color : theme.dividerColor))),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label,
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: selected
                                  ? theme.colorScheme.onSurface
                                  : muted)),
                      const SizedBox(height: 2),
                      FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(fmtMoney(amount),
                              style: theme.textTheme.titleMedium?.copyWith(
                                  color: selected ? null : muted,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ])))
                    ]))));
  }
}

/// Pengeluaran minggu atau bulan ini dan kategori terbesarnya.
class _SpendingCard extends StatefulWidget {
  final OverviewModel model;
  final void Function(ReportCategory, ReportPeriod) onOpen;
  const _SpendingCard({required this.model, required this.onOpen});
  @override
  State<_SpendingCard> createState() => _SpendingCardState();
}

class _SpendingCardState extends State<_SpendingCard> {
  bool _week = false;

  @override
  Widget build(BuildContext context) {
    final period = _week ? widget.model.week : widget.model.month;
    final before = _week ? 'minggu lalu' : 'bulan lalu';
    final change = period.change;
    final text = Theme.of(context).textTheme;
    final color = toneColor(context, 'expense');
    return AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilterChips(
          options: const {'week': 'Minggu ini', 'month': 'Bulan ini'},
          selected: _week ? 'week' : 'month',
          onSelected: (v) => setState(() => _week = v == 'week')),
      const SizedBox(height: AppSpace.md),
      FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(fmtMoney(period.expense),
              style: text.headlineSmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()]))),
      const SizedBox(height: 2),
      Text(
          change == null
              ? 'Tidak ada pengeluaran pada hari yang sama $before.'
              : change.round() == 0
                  ? 'Sama dengan $before pada hari yang sama.'
                  : '${change.abs().round()}% lebih '
                      '${change > 0 ? 'tinggi' : 'rendah'} dari $before '
                      '(${fmtMoney(period.previous)}).',
          style: text.bodySmall),
      if (period.categories.isEmpty)
        Padding(
            padding: const EdgeInsets.only(top: AppSpace.lg),
            child: Text('Belum ada pengeluaran ${_week ? 'minggu' : 'bulan'} ini.',
                style: text.bodyMedium))
      else ...[
        const SizedBox(height: AppSpace.sm),
        for (final category in period.categories.take(5))
          CategoryShareRow(
              name: category.name,
              value: fmtMoney(category.amount),
              share: period.expense > 0 ? category.amount / period.expense : 0,
              color: color,
              onTap: () => widget.onOpen(category,
                  _week ? ReportPeriod.week : ReportPeriod.month))
      ]
    ]));
  }
}
