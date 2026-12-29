import 'package:flutter/material.dart';
import '../service/access_store.dart';
import '../service/api.dart';
import '../store/app_store.dart';
import '../theme.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart';
import '../util/list_page.dart';
import '../widgets/account_picker.dart';
import '../widgets/balance_card.dart';
import '../widgets/common.dart';
import 'transaksi_screen.dart';

class DashboardScreen extends StatefulWidget {
  final VoidCallback? onViewTransactions;
  final VoidCallback? onViewAccounts;
  final VoidCallback? onViewReport;
  const DashboardScreen(
      {super.key,
      this.onViewTransactions,
      this.onViewAccounts,
      this.onViewReport});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  GateState _gate = const GateState(status: GateStatus.loading);

  /// Transaksi terbaru beserta total seluruh kantong.
  ListPage? _recent;
  bool _loading = false, _opening = false;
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
    if (gate.status == GateStatus.ready && gate.account != null)
      await _load(gate.account!);
  }

  Future<void> _load(Map<String, dynamic> account) async {
    final id = '${account['id']}';
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final recent = await api.pageTransaksi(id, limit: 4);
      if (!mounted) return;
      setState(() {
        _recent = recent;
        _loading = false;
      });
      AppStore.instance.prefetchKategori(id);
    } catch (e) {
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
    await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => TransactionEditorSheet(
            akunId: account['id'],
            kategori: categories,
            defaultJenis: 2,
            onSaved: () async {
              AppStore.instance.invalidateData('${account['id']}');
              await _refreshAfterSave();
            }));
  }

  @override
  Widget build(BuildContext context) {
    if (_gate.status == GateStatus.loading) {
      return const WithLoading(
          loading: true, text: 'Memeriksa kantong…', child: SizedBox.shrink());
    }
    if (_gate.status != GateStatus.ready)
      return AccountGateView(gate: _gate, onResolved: _evaluate);
    final account = _gate.account!;
    final recent = _recent?.rows ?? [];
    final summary = _recent?.summary ?? const {};
    final accounts = AppStore.instance.accounts;
    final canCreate = AccessStore.instance.can('transaksi', 'initiate') &&
        !_loading &&
        _error == null;
    return Stack(children: [
      RefreshIndicator(
          onRefresh: () async {
            AppStore.instance.refresh();
            await _evaluate();
          },
          child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
              children: [
                BalanceCard(
                    account: account,
                    hidden: _hideBalance,
                    onToggle: () =>
                        setState(() => _hideBalance = !_hideBalance),
                    onPick: () async {
                      if (await pickAccountAndActivate(context) && mounted)
                        await _evaluate();
                    },
                    onCreate: canCreate ? _create : null,
                    onAccounts: widget.onViewAccounts,
                    onReport: widget.onViewReport),
                const SizedBox(height: 20),
                WithLoading(
                    loading: _loading,
                    error: _error,
                    onRetry: () => _load(account),
                    text: 'Memuat ringkasan transaksi…',
                    child: Column(children: [
                      if (_recent != null)
                        AdaptiveTiles(minWidth: 136, children: [
                          _MetricCard(
                              label: 'Pemasukan',
                              value: fmtMoney(summary['income'], wrap: true),
                              icon: Icons.south_west_rounded,
                              tone: 'income'),
                          _MetricCard(
                              label: 'Pengeluaran',
                              value: fmtMoney(summary['expense'], wrap: true),
                              icon: Icons.north_east_rounded,
                              tone: 'expense'),
                        ]),
                      const SizedBox(height: 4),
                      Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                              'Berdasarkan seluruh transaksi kantong aktif.',
                              style: Theme.of(context).textTheme.bodySmall)),
                    ])),
                if (accounts.isNotEmpty && widget.onViewAccounts != null) ...[
                  const SizedBox(height: 22),
                  SectionHeader(
                      title: 'Kantong saya',
                      actionLabel: 'Semua (${AppStore.instance.accountsTotal})',
                      onAction: widget.onViewAccounts),
                  const SizedBox(height: 8),
                  AdaptiveTiles(minWidth: 140, children: [
                    for (final pocket in accounts.take(2))
                      AppCard(
                          onTap: () async {
                            final id = toNum(pocket['id'])?.toInt();
                            if (id != null) {
                              AppStore.instance.setActiveAccount(id);
                              await _evaluate();
                            }
                          },
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.account_balance_wallet_outlined,
                                    color:
                                        Theme.of(context).colorScheme.primary),
                                const SizedBox(height: 12),
                                Text('${pocket['name'] ?? 'Kantong'}',
                                    style:
                                        Theme.of(context).textTheme.titleSmall,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 4),
                                Text('${pocket['accountNumber'] ?? ''}',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 14),
                                Text('Saldo',
                                    style:
                                        Theme.of(context).textTheme.bodySmall),
                                Text(
                                    _hideBalance
                                        ? '••••••'
                                        : fmtMoney(pocket['saldo'], wrap: true),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                              ])),
                  ]),
                ],
                const SizedBox(height: 24),
                SectionHeader(
                    title: 'Transaksi terbaru',
                    actionLabel:
                        widget.onViewTransactions == null ? null : 'Riwayat',
                    onAction: widget.onViewTransactions),
                const SizedBox(height: 8),
                if (!_loading && _error == null)
                  if (recent.isEmpty)
                    const AppCard(
                        child: EmptyState(
                            icon: Icons.receipt_long_outlined,
                            text: 'Belum ada transaksi di kantong ini.',
                            hint:
                                'Catat pemasukan atau pengeluaran pertama Anda.'))
                  else
                    for (final row in recent)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AppCard(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 4),
                              onTap: widget.onViewTransactions,
                              child: TransactionTile(row: row))),
              ])),
      if (canCreate)
        Positioned(
            right: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
                heroTag: 'dashboard-create',
                elevation: 1,
                focusElevation: 2,
                hoverElevation: 2,
                onPressed: _create,
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
                icon: const Icon(Icons.edit_square),
                label: const Text('Catat transaksi'))),
    ]);
  }
}

class _MetricCard extends StatelessWidget {
  final String label, value, tone;
  final IconData icon;
  const _MetricCard(
      {required this.label,
      required this.value,
      required this.tone,
      required this.icon});
  @override
  Widget build(BuildContext context) => AppCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
                color: toneSoft(context, tone),
                borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: toneColor(context, tone), size: 22)),
        const SizedBox(height: 12),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        Text(value, style: Theme.of(context).textTheme.titleMedium),
      ]));
}
