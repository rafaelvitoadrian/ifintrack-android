import 'package:flutter/material.dart';

import 'package:flutter/services.dart' show HapticFeedback;

import '../service/access_store.dart';
import '../service/api.dart';
import '../store/app_store.dart';
import '../theme.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart';
import '../util/list_page.dart';
import '../widgets/account_picker.dart';
import '../widgets/app_sheet.dart';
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

  @override
  Widget build(BuildContext context) {
    if (_gate.status == GateStatus.loading) {
      return const ScreenLoading(text: 'Memeriksa kantong…');
    }
    if (_gate.status != GateStatus.ready)
      return AccountGateView(gate: _gate, onResolved: _evaluate);
    final account = _gate.account!;
    final recent = _recent?.rows ?? [];
    final summary = _recent?.summary ?? const {};
    final hidden = BalancePrivacy.hidden(context);
    final accounts = AppStore.instance.accounts;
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
                  account: account,
                  onCreate: canCreate ? _create : null,
                  onAccounts: widget.onViewAccounts,
                  onReport: widget.onViewReport),
              const SizedBox(height: AppSpace.lg),
              WithLoading(
                  loading: _loading,
                  error: _error,
                  onRetry: () => _load(account),
                  text: 'Memuat ringkasan transaksi…',
                  child: CashFlowCard(
                      caption: 'Seluruh transaksi di kantong ini',
                      income: toNum(summary['income']) ?? 0,
                      expense: toNum(summary['expense']) ?? 0)),
              if (accounts.length > 1 && widget.onViewAccounts != null) ...[
                const SizedBox(height: AppSpace.xxl),
                SectionHeader(
                    title: 'Kantong saya',
                    actionLabel: 'Semua (${AppStore.instance.accountsTotal})',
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
              const SizedBox(height: AppSpace.xxl),
              SectionHeader(
                  title: 'Transaksi terbaru',
                  actionLabel:
                      widget.onViewTransactions == null ? null : 'Riwayat',
                  onAction: widget.onViewTransactions),
              const SizedBox(height: AppSpace.sm),
              if (!_loading && _error == null)
                recent.isEmpty
                    ? EmptyState(
                        text: 'Belum ada transaksi di kantong ini.',
                        hint: canCreate
                            ? 'Pilih Catat kas untuk menambahkan yang pertama.'
                            : null)
                    : RowGroup(children: [
                        for (final row in recent)
                          TransactionTile(
                              row: row, onTap: widget.onViewTransactions)
                      ])
            ]));
  }
}
