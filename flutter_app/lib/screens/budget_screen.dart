import 'package:flutter/material.dart';

import '../service/access_store.dart';
import '../service/api.dart';
import '../store/app_store.dart';
import '../theme.dart';
import '../util/budget.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart';
import '../util/transaction_filters.dart';
import '../widgets/account_picker.dart';
import '../widgets/app_sheet.dart';
import '../widgets/budget_tile.dart';
import '../widgets/common.dart';
import '../widgets/form_fields.dart';

/// Batas pengeluaran kantong aktif, per kategori atau seluruhnya.
class BudgetScreen extends StatefulWidget {
  const BudgetScreen({super.key});
  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen> {
  GateState _gate = const GateState(status: GateStatus.loading);

  /// null sebelum dimuat, atau bila server belum mendukung anggaran.
  List<Budget>? _budgets;
  bool _loading = true;
  Object? _error;
  bool get _canEdit => AccessStore.instance.can('transaksi', 'initiate');
  int get _account => toNum(_gate.account!['id'])!.toInt();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final gate = await AppStore.instance.evaluateGate();
    if (!mounted) return;
    setState(() {
      _gate = gate;
      _error = null;
    });
    if (gate.status != GateStatus.ready) return;
    try {
      final budgets = await api.budgets('$_account', DateTime.now());
      if (mounted) setState(() => _budgets = budgets);
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Budget? budget]) async {
    final categories = categoriesForDirection(
        await AppStore.instance
            .loadKategori('$_account')
            .catchError((_) => <Map<String, dynamic>>[]),
        2);
    if (!mounted) return;
    final amount = TextEditingController(text: amountText(budget?.amount));
    var category = budget?.categoryId;
    var period = budget?.period ?? 'month';
    final style = Theme.of(context).textTheme.bodyMedium;
    final radius = BorderRadius.circular(AppRadius.md);
    final saved = await showFormSheet(context,
        title: budget == null ? 'Buat anggaran' : 'Ubah anggaran',
        submitLabel: 'Simpan',
        children: [
          AmountField(controller: amount, label: 'Batas pengeluaran'),
          DropdownButtonFormField<int?>(
              isExpanded: true,
              style: style,
              borderRadius: radius,
              initialValue: categories.any((row) => toNum(row['id']) == category)
                  ? category
                  : null,
              decoration: const InputDecoration(labelText: 'Batasi'),
              items: [
                const DropdownMenuItem(child: Text('Semua pengeluaran')),
                for (final row in categories)
                  DropdownMenuItem(
                      value: toNum(row['id'])?.toInt(),
                      child: Text('${row['category_name']}',
                          overflow: TextOverflow.ellipsis))
              ],
              onChanged: (v) => category = v),
          DropdownButtonFormField<String>(
              isExpanded: true,
              style: style,
              borderRadius: radius,
              initialValue: period,
              decoration: const InputDecoration(
                  labelText: 'Periode',
                  helperText: 'Hitungannya mulai lagi setiap Senin atau tanggal 1',
                  helperMaxLines: 2),
              items: [
                for (final option in budgetPeriods.entries)
                  DropdownMenuItem(
                      value: option.key, child: Text(option.value.label))
              ],
              onChanged: (v) => period = v!)
        ],
        onSubmit: () async {
          await api.saveBudget(
              id: budget?.id,
              account: _account,
              categoryId: category,
              period: period,
              amount: parseAmount(amount.text)!);
          return true;
        });
    if (!saved || !mounted) return;
    showSnack(context, 'Anggaran disimpan.');
    _changed();
  }

  /// Beranda juga menampilkan anggaran.
  void _changed() {
    AppStore.instance.refresh();
    _load();
  }

  Future<void> _delete(Budget budget) async {
    final deleted = await confirmDelete(context,
        title: 'Hapus anggaran?',
        message: 'Batas ${budgetPeriods[budget.period]!.label.toLowerCase()} '
            'untuk “${budget.name}” akan dihapus. Transaksinya tetap ada.',
        inUse: 'Anggaran ini sedang dipakai data lain.',
        delete: () => api.deleteBudget(budget.id));
    if (!deleted || !mounted) return;
    showSnack(context, 'Anggaran dihapus.');
    _changed();
  }

  void _open(Budget budget) {
    showDetailSheet(context,
        title: 'Detail anggaran',
        name: '${budget.name}, ${budgetPeriods[budget.period]!.now.toLowerCase()}',
        amount: fmtMoney(budget.amount),
        pairs: [
          ('Terpakai',
              '${fmtMoney(budget.spent)} (${(budget.used * 100).round()}%)'),
          ('Sisa hari', '${budget.daysLeft}'),
          ('Periode',
              '${fmtDate(budget.from?.toIso8601String())} – ${fmtDate(budget.to?.toIso8601String())}'),
          ('Keterangan', budget.status.text),
        ],
        destructive: _canEdit ? ('Hapus', () => _delete(budget)) : null,
        primary: _canEdit ? ('Ubah', () => _edit(budget)) : null);
  }

  @override
  Widget build(BuildContext context) {
    if (_gate.status == GateStatus.loading) {
      return const ScreenLoading(text: 'Memeriksa kantong…');
    }
    if (_gate.status != GateStatus.ready) {
      return AccountGateView(
          gate: _gate,
          onResolved: _load,
          subtitle: 'Anggaran melekat pada satu kantong. Pilih kantong untuk '
              'melanjutkan.');
    }
    final budgets = _budgets;
    return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
            padding: kScreenPadding,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              PageHeader(
                  title: 'Anggaran',
                  subtitle: '${_gate.account!['name'] ?? 'Kantong'}',
                  actions: [
                    if (budgets?.isNotEmpty == true && _canEdit)
                      FilledButton.icon(
                          onPressed: () => _edit(),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Tambah'))
                  ]),
              WithLoading(
                  loading: _loading,
                  error: _error,
                  onRetry: _load,
                  text: 'Memuat anggaran…',
                  child: _list(budgets)),
            ]));
  }

  Widget _list(List<Budget>? budgets) {
    if (budgets == null) {
      return const EmptyState(
          icon: Icons.cloud_off_rounded,
          text: 'Server ini belum mendukung anggaran.',
          hint: 'Perbarui backend, lalu buka halaman ini lagi.');
    }
    if (budgets.isEmpty) {
      return EmptyState(
          text: 'Belum ada anggaran di kantong ini',
          hint: 'Batasi satu kategori, misalnya makan, atau semua pengeluaran. '
              'Anda akan melihat sisanya setiap saat.',
          action: _canEdit
              ? FilledButton(
                  onPressed: () => _edit(), child: const Text('Buat anggaran'))
              : null);
    }
    final groups = {
      for (final period in budgetPeriods.keys)
        period: budgets.where((b) => b.period == period).toList()
          ..sort((a, b) => b.used.compareTo(a.used))
    }..removeWhere((_, rows) => rows.isEmpty);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, group) in groups.entries.indexed) ...[
        if (i > 0) const SizedBox(height: AppSpace.xl),
        SectionHeader(title: budgetPeriods[group.key]!.now),
        const SizedBox(height: AppSpace.sm),
        RowGroup(children: [
          for (final budget in group.value)
            BudgetTile(budget: budget, onTap: () => _open(budget))
        ])
      ]
    ]);
  }
}
