/// Memilih baris hanya menutup sheet; pickAccountAndActivate menerapkan
/// pilihan ke AppStore sehingga semua layar memakai kantong yang sama.
library;

import 'package:flutter/material.dart';

import 'package:flutter/services.dart' show HapticFeedback;

import '../service/api.dart';
import '../store/app_store.dart';
import '../theme.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart' show fmtMoney;
import '../util/list_page.dart';
import 'app_sheet.dart';
import 'common.dart';
import 'paged_rows.dart';

/// Buka bottom sheet pilih akun; mengembalikan akun terpilih (atau null).
Future<Map<String, dynamic>?> showAccountPicker(
  BuildContext context, {
  bool? hideBalance,
}) async {
  final hidden = hideBalance ?? BalancePrivacy.hidden(context);
  return showAppSheet<Map<String, dynamic>>(
    context,
    (_) => _AccountPickerSheet(store: AppStore.instance, hidden: hidden),
  );
}

/// Buka picker DAN terapkan pilihan sebagai kantong aktif.
/// Mengembalikan true bila kantong berhasil diganti.
Future<bool> pickAccountAndActivate(
  BuildContext context, {
  bool? hideBalance,
}) async {
  final account = await showAccountPicker(context, hideBalance: hideBalance);
  if (account == null) return false;
  final id = toNum(account['id'])?.toInt();
  if (id == null) return false;
  AppStore.instance.setActiveAccount(id, account: account);
  return true;
}

class AccountGateView extends StatelessWidget {
  final GateState gate;
  final String? subtitle;
  final Future<void> Function() onResolved;

  const AccountGateView({
    super.key,
    required this.gate,
    required this.onResolved,
    this.subtitle,
  });

  bool get _noAccounts => gate.status == GateStatus.noAccounts;

  @override
  Widget build(BuildContext context) {
    final error = gate.error;
    return Center(
      child: SingleChildScrollView(
        padding: kScreenPadding,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          EmptyState(
            text: _noAccounts ? 'Belum ada kantong' : 'Pilih kantong aktif',
            hint: subtitle ??
                (_noAccounts
                    ? 'Buat kantong lebih dulu, lalu pilih sebagai kantong aktif.'
                    : gate.stale
                        ? 'Kantong yang sebelumnya dipilih sudah tidak ada. Silakan pilih ulang.'
                        : 'Ada ${gate.listLength} kantong . Data yang tampil mengikuti kantong pilihan Anda.'),
            action: FilledButton(
              onPressed: () async {
                final changed = await pickAccountAndActivate(context);
                if (changed) await onResolved();
              },
              child: const Text('Pilih dari daftar'),
            ),
          ),
          if (error != null) ErrorBlock(error: error, onRetry: onResolved)
        ]),
      ),
    );
  }
}

class _AccountPickerSheet extends StatefulWidget {
  final AppStore store;
  final bool hidden;
  const _AccountPickerSheet({required this.store, required this.hidden});

  @override
  State<_AccountPickerSheet> createState() => _AccountPickerSheetState();
}

class _AccountPickerSheetState extends State<_AccountPickerSheet> {
  String _query = '';

  /// Halaman pertama tanpa pencarian memakai cache [AppStore].
  late final _list = PagedList((page) async {
    if (page > 1 || _query.trim().isNotEmpty) {
      return api.pageAkun(search: _query, page: page);
    }
    final rows = await widget.store.load(force: widget.store.accounts.isEmpty);
    return ListPage(rows, widget.store.accountsTotal);
  })
    ..addListener(_changed);

  @override
  void initState() {
    super.initState();
    _list.reload();
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => AppSheet(
      title: 'Pilih kantong',
      subtitle: '${widget.store.accountsTotal} kantong terdaftar',
      closeTooltip: 'Tutup pilihan kantong',
      body: Column(children: [
        Padding(
            key: const ValueKey('account-search'),
            padding: const EdgeInsets.fromLTRB(
                AppSpace.xl, AppSpace.sm, AppSpace.xl, AppSpace.md),
            child: ListSearchField(
                label: 'Cari kantong',
                hint: 'Nama atau nomor rekening',
                onChanged: (v) {
                  setState(() => _query = v);
                  _list.searchChanged(v);
                })),
        Expanded(
            child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.xl, 0, AppSpace.xl, AppSpace.xl),
                child: PagedRows(
                    list: _list,
                    loadingText: 'Memuat kantong…',
                    noun: 'kantong',
                    empty: EmptyState(
                        icon: Icons.search_off_rounded,
                        text: _query.trim().isEmpty
                            ? 'Belum ada kantong.'
                            : 'Tidak ada kantong yang cocok.',
                        hint: _query.trim().isEmpty
                            ? 'Buat kantong lewat menu Kantong.'
                            : 'Coba kata kunci lain.'),
                    builder: (i) {
                      final a = _list.rows[i];
                      final active = toNum(a['id'])?.toInt() ==
                          widget.store.activeAccountId;
                      return AppRow(
                          leading: Icon(
                              active
                                  ? Icons.check_circle_rounded
                                  : Icons.account_balance_wallet_outlined,
                              semanticLabel: active ? 'Kantong aktif' : null,
                              color: Theme.of(context).colorScheme.primary),
                          title: '${a['name'] ?? '(tanpa nama)'}',
                          subtitle:
                              '${a['accountNumber'] ?? 'Nomor belum tersedia'} ',
                          value: widget.hidden
                              ? '••••••'
                              : fmtMoney(a['saldo'], wrap: true),
                          valueSemantics:
                              widget.hidden ? 'Saldo disembunyikan' : null,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.pop(context, a);
                          });
                    })))
      ]));
}
