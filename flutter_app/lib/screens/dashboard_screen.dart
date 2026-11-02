/// screens/dashboard_screen.dart - "Beranda" mengikuti showcase Fintrack:
///   - Kartu hero gradient berisi saldo + pemilih akun
///   - Dua kartu metrik (pemasukan / pengeluaran) dengan delta
///   - Donut chart komposisi kategori + legenda
///   - Daftar transaksi terbaru
///
/// Logika agregasi identik dengan versi web (dashboard.js): jumlahkan
/// nominal per jenis (1=CREDIT, 2=DEBIT), kelompokkan per kategori,
/// ambil 10 transaksi terbaru.
library;

import 'package:flutter/material.dart';

import '../store/app_store.dart';
import '../theme.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart';
import '../widgets/account_picker.dart';
import '../widgets/brand.dart';
import '../widgets/balance_card.dart';
import '../widgets/common.dart';

typedef _DashboardData = ({
  num income,
  num expense,
  num net,
  int count,
  List<({String name, num amount, int count})> slices,
  List<Map<String, dynamic>> recent,
  bool categoriesUnavailable,
});

class DashboardScreen extends StatefulWidget {
  final VoidCallback? onViewTransactions;
  const DashboardScreen({super.key, this.onViewTransactions});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  GateState _gate = const GateState(status: GateStatus.loading);
  List<Map<String, dynamic>>? _transactions;
  List<Map<String, dynamic>> _categories = [];
  bool _loading = false;
  Object? _error;
  bool _hideBalance = false;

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
    if (gate.status == GateStatus.ready && gate.account != null) {
      await _load(gate.account!);
    }
  }

  Future<void> _load(Map<String, dynamic> account) async {
    final id = '${account['id']}';
    final cachedT = AppStore.instance.cachedTransaksi(id);
    final cachedC = AppStore.instance.cachedKategori(id);
    if (cachedT != null) {
      // Cache masih segar: gambar langsung, tanpa spinner.
      setState(() {
        _transactions = cachedT;
        if (cachedC != null) _categories = cachedC;
        _loading = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        AppStore.instance.loadTransaksi(id),
        AppStore.instance
            .loadKategori(id)
            .catchError((_) => <Map<String, dynamic>>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _transactions = results[0];
        _categories = results[1];
        _loading = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  List<Map<String, dynamic>>? _modelTransactions;
  List<Map<String, dynamic>>? _modelCategories;
  _DashboardData? _cachedModel;
  _DashboardData? _model() {
    if (identical(_modelTransactions, _transactions) &&
        identical(_modelCategories, _categories)) return _cachedModel;
    _modelTransactions = _transactions;
    _modelCategories = _categories;
    final transactions = _transactions;
    if (transactions == null) return null;
    final catName = <num, String>{
      for (final c in _categories)
        if (toNum(c['id']) != null) toNum(c['id'])!: '${c['category_name']}',
    };
    num income = 0, expense = 0;
    final byCategory = <String, ({num amount, int count})>{};
    var withCategory = 0;
    for (final t in transactions) {
      final amount = toNum(t['nominal']) ?? 0;
      final jenis = toNum(t['jenis']);
      if (jenis != 1 && jenis != 2) continue;
      if (jenis == 1) {
        income += amount;
      } else {
        expense += amount;
      }
      final id = toNum(t['category'] is Map ? t['category']['id'] : null);
      final name = catName[id] ??
          (t['category'] is Map
              ? '${t['category']['category_name'] ?? ''}'
              : '');
      if (name.isNotEmpty) withCategory++;
      final key = name.isEmpty ? 'Tanpa kategori' : name;
      if (jenis != 2) continue;
      final prev = byCategory[key];
      byCategory[key] = (
        amount: (prev?.amount ?? 0) + amount,
        count: (prev?.count ?? 0) + 1,
      );
    }

    // Backend tidak mengembalikan kategori pada endpoint baca (selalu null).
    // Daripada menampilkan donut satu irisan "Tanpa kategori", kelompokkan
    // menurut jenis transaksi dan beri tahu pengguna alasannya.
    final categoriesUnavailable =
        withCategory == 0 && byCategory.length <= 1 && transactions.isNotEmpty;

    final slices = categoriesUnavailable
        ? [
            if (income > 0) (name: 'Pemasukan', amount: income, count: 0),
            if (expense > 0) (name: 'Pengeluaran', amount: expense, count: 0),
          ]
        : (byCategory.entries
            .map((e) =>
                (name: e.key, amount: e.value.amount, count: e.value.count))
            .toList()
          ..sort((a, b) => b.amount.compareTo(a.amount)));

    final recent = <Map<String, dynamic>>[];
    for (final transaction in transactions) {
      final index = recent.indexWhere((row) =>
          '${row['transactionDate'] ?? ''}'
              .compareTo('${transaction['transactionDate'] ?? ''}') <
          0);
      recent.insert(index < 0 ? recent.length : index, transaction);
      if (recent.length > 6) recent.removeLast();
    }
    return _cachedModel = (
      income: income,
      expense: expense,
      net: income - expense,
      count: transactions.length,
      slices: slices,
      recent: recent.take(6).toList(),
      categoriesUnavailable: categoriesUnavailable,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_gate.status == GateStatus.loading) {
      return const WithLoading(
          loading: true, text: 'Memeriksa akun…', child: SizedBox.shrink());
    }
    if (_gate.status == GateStatus.noAccounts ||
        _gate.status == GateStatus.gate) {
      return AccountGateView(gate: _gate, onResolved: _evaluate);
    }

    final account = _gate.account!;
    final model = _model();
    final dark = isDarkMode(context);

    return RefreshIndicator(
      onRefresh: () async {
        AppStore.instance.refresh();
        await _evaluate();
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // ---------- Hero saldo ----------
          BalanceCard(
              account: account,
              hidden: _hideBalance,
              onToggle: () => setState(() => _hideBalance = !_hideBalance),
              onPick: () async {
                final changed = await pickAccountAndActivate(context);
                if (changed && mounted) _evaluate();
              }),
          const SizedBox(height: 16),

          WithLoading(
            loading: _loading,
            error: _error,
            onRetry: () => _load(account),
            text: 'Memuat transaksi…',
            child: model == null
                ? const SizedBox.shrink()
                : Column(children: [
                    // ---------- Metrik ----------
                    AdaptiveTiles(minWidth: 136, children: [
                      _MetricCard(
                        label: 'Total Pemasukan',
                        value: fmtMoney(model.income),
                        icon: Icons.south_west_rounded,
                        tone: 'success',
                        caption: '${model.count} transaksi',
                      ),
                      _MetricCard(
                        label: 'Total Pengeluaran',
                        value: fmtMoney(model.expense),
                        icon: Icons.north_east_rounded,
                        tone: 'danger',
                        caption: model.income > 0
                            ? '${(model.expense / model.income * 100).toStringAsFixed(0)}% dari pemasukan'
                            : 'belum ada pemasukan',
                      )
                    ]),
                    const SizedBox(height: 10),
                    AppCard(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      child: Row(children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: (model.net >= 0
                                    ? AppColors.income
                                    : AppColors.expense)
                                .withValues(alpha: dark ? 0.20 : 0.12),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            model.net >= 0
                                ? Icons.trending_up_rounded
                                : Icons.trending_down_rounded,
                            size: 19,
                            color: model.net >= 0
                                ? AppColors.income
                                : AppColors.expense,
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Selisih arus kas',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium),
                                const SizedBox(height: 1),
                                Text(
                                  fmtMoney(model.net),
                                  style: TextStyle(
                                    fontFamily: 'Poppins',
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: model.net >= 0
                                        ? AppColors.income
                                        : AppColors.expense,
                                  ),
                                ),
                              ]),
                        ),
                        ToneBadge(
                          model.net >= 0 ? 'Surplus' : 'Defisit',
                          tone: model.net >= 0 ? 'success' : 'danger',
                        ),
                      ]),
                    ),
                    const SizedBox(height: 16),

                    // ---------- Donut komposisi ----------
                    Panel(
                      title: model.categoriesUnavailable
                          ? 'Komposisi Arus Kas'
                          : 'Pengeluaran per Kategori',
                      subtitle: model.categoriesUnavailable
                          ? 'Ringkasan pemasukan dan pengeluaran'
                          : 'Berdasarkan seluruh transaksi kantong ini',
                      child: Column(children: [
                        if (model.slices.isEmpty)
                          const EmptyState(
                            icon: Icons.pie_chart_outline_rounded,
                            text: 'Belum ada transaksi pada kantong ini.',
                          )
                        else ...[
                          Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                DonutChart(
                                  size: 124,
                                  thickness: 15,
                                  slices: [
                                    for (var i = 0;
                                        i < model.slices.take(6).length;
                                        i++)
                                      (
                                        label: model.slices[i].name,
                                        value:
                                            model.slices[i].amount.toDouble(),
                                        color: AppColors
                                            .chips[i % AppColors.chips.length],
                                      ),
                                  ],
                                  center: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text('Total',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall),
                                        const SizedBox(height: 1),
                                        Text(
                                          compactMoney(
                                              (model.categoriesUnavailable
                                                  ? model.income + model.expense
                                                  : model.expense)),
                                          style: const TextStyle(
                                            fontFamily: 'Poppins',
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ]),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(children: [
                                    for (var i = 0;
                                        i < model.slices.take(6).length;
                                        i++)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 3),
                                        child: Row(children: [
                                          Container(
                                            width: 8,
                                            height: 8,
                                            decoration: BoxDecoration(
                                              color: AppColors.chips[
                                                  i % AppColors.chips.length],
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                            ),
                                          ),
                                          const SizedBox(width: 7),
                                          Expanded(
                                            child: Text(
                                              model.slices[i].name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelSmall,
                                            ),
                                          ),
                                          Text(
                                            '${(model.slices[i].amount / ((model.categoriesUnavailable ? model.income + model.expense : model.expense)) * 100).toStringAsFixed(0)}%',
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ]),
                                      ),
                                  ]),
                                ),
                              ]),
                        ],
                      ]),
                    ),

                    // ---------- Transaksi terbaru ----------
                    Panel(
                      title: 'Transaksi Terbaru',
                      actions: [
                        TextButton(
                          onPressed: widget.onViewTransactions,
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: const Size(48, 48),
                            tapTargetSize: MaterialTapTargetSize.padded,
                          ),
                          child: const Text('Lihat semua',
                              style: TextStyle(fontSize: 12)),
                        ),
                      ],
                      child: model.recent.isEmpty
                          ? const EmptyState(
                              icon: Icons.receipt_long_outlined,
                              text: 'Belum ada transaksi.',
                            )
                          : Column(children: [
                              for (var i = 0; i < model.recent.length; i++) ...[
                                if (i > 0)
                                  Divider(
                                    height: 1,
                                    color: Theme.of(context)
                                        .dividerColor
                                        .withValues(alpha: 0.5),
                                  ),
                                TransactionTile(row: model.recent[i]),
                              ],
                            ]),
                    ),
                  ]),
          ),
        ],
      ),
    );
  }
}

/// Kartu metrik bergaya showcase: label kecil, nominal besar, ikon berwarna.
class _MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final String tone;
  final String? caption;
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.tone,
    this.caption,
  });

  @override
  Widget build(BuildContext context) {
    final color = toneColor(context, tone);
    final dark = isDarkMode(context);
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.14 : 0.09),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: color.withValues(alpha: 0.20)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(icon, size: 12, color: color),
          ),
        ]),
        const SizedBox(height: 7),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: color,
            ),
          ),
        ),
        if (caption != null) ...[
          const SizedBox(height: 2),
          Text(
            caption!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style:
                TextStyle(fontSize: 10, color: color.withValues(alpha: 0.85)),
          ),
        ],
      ]),
    );
  }
}
