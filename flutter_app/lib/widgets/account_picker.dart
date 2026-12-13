/// Memilih baris hanya menutup sheet; pickAccountAndActivate menerapkan
/// pilihan ke AppStore sehingga semua layar memakai kantong yang sama.
library;

import 'package:flutter/material.dart';

import '../store/app_store.dart';
import '../theme.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart' show fmtMoney;
import 'common.dart';

/// Buka bottom sheet pilih akun; mengembalikan akun terpilih (atau null).
Future<Map<String, dynamic>?> showAccountPicker(
  BuildContext context, {
  bool? hideBalance,
}) async {
  final hidden = hideBalance ?? BalancePrivacy.hidden(context);
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) =>
        _AccountPickerSheet(store: AppStore.instance, hidden: hidden),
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
  AppStore.instance.setActiveAccount(id);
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
        padding: const EdgeInsets.all(24),
        child: AppCard(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                gradient: kBrandGradient,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(
                _noAccounts
                    ? Icons.account_balance_wallet_outlined
                    : Icons.touch_app_rounded,
                color: Colors.white,
                size: 30,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _noAccounts ? 'Belum ada kantong' : 'Pilih kantong aktif',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              subtitle ??
                  (_noAccounts
                      ? 'Buat akun keuangan lebih dulu, lalu pilih sebagai kantong aktif.'
                      : gate.stale
                          ? 'Kantong yang sebelumnya dipilih sudah tidak ada. Silakan pilih ulang.'
                          : 'Ada ${gate.listLength} kantong terdaftar. Pilih satu agar data yang tampil sesuai keinginan Anda.'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (error != null) ...[
              const SizedBox(height: 10),
              ErrorBlock(error: error, onRetry: onResolved),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () async {
                final changed = await pickAccountAndActivate(context);
                if (changed) await onResolved();
              },
              icon: const Icon(Icons.list_alt_rounded, size: 18),
              label: const Text('Pilih dari daftar'),
            ),
          ]),
        ),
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
  List<Map<String, dynamic>> _accounts = [];
  bool _loading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list =
          await widget.store.load(force: widget.store.accounts.isEmpty);
      if (!mounted) return;
      setState(() {
        _accounts = list;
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

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _accounts;
    return _accounts.where((a) {
      return ['name', 'accountNumber', 'description']
          .any((k) => '${a[k] ?? ''}'.toLowerCase().contains(q));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final dark = isDarkMode(context);
    final filtered = _filtered;
    final available = MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom;
    final compact = available < 320 ||
        (available < 440 && MediaQuery.textScalerOf(context).scale(1) > 1.3);
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.78,
        decoration: BoxDecoration(
          color: dark ? AppColors.cardDark : Colors.white,
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
        child: Column(children: [
          if (!compact) ...[
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 10, 6),
              child: Row(children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Pilih Kantong',
                            style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 2),
                        Text(
                          '${_accounts.length} kantong terdaftar',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ]),
                ),
                IconButton(
                  tooltip: 'Tutup pilihan kantong',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ]),
            ),
          ],
          Padding(
            key: const ValueKey('account-search'),
            padding: EdgeInsets.fromLTRB(20, compact ? 8 : 0, 20, 0),
            child: ListSearchField(
              label: 'Cari kantong',
              hint: 'Nama atau nomor rekening',
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(strokeWidth: 2.4))
                : _error != null
                    ? SingleChildScrollView(
                        padding: const EdgeInsets.all(20),
                        child: ErrorBlock(error: _error, onRetry: _load),
                      )
                    : filtered.isEmpty
                        ? SingleChildScrollView(
                            child: EmptyState(
                              icon: Icons.search_off_rounded,
                              text: _accounts.isEmpty
                                  ? 'Belum ada kantong.'
                                  : 'Tidak ada kantong yang cocok.',
                              hint: _accounts.isEmpty
                                  ? 'Buat akun keuangan lewat menu Kantong.'
                                  : 'Coba kata kunci lain.',
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              final a = filtered[i];
                              final active = toNum(a['id'])?.toInt() ==
                                  widget.store.activeAccountId;
                              final name = '${a['name'] ?? '(tanpa nama)'}';
                              final color = AppColors.chipFor(name);
                              return InkWell(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md),
                                onTap: () => Navigator.pop(context, a),
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: active
                                        ? color.withValues(
                                            alpha: dark ? 0.20 : 0.10)
                                        : (dark
                                            ? AppColors.cardDark2
                                            : AppColors.bgLight),
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.md),
                                    border: Border.all(
                                      color: active
                                          ? color.withValues(alpha: 0.5)
                                          : Theme.of(context)
                                              .dividerColor
                                              .withValues(alpha: 0.7),
                                    ),
                                  ),
                                  child: Row(children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: color.withValues(
                                            alpha: dark ? 0.25 : 0.15),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                          Icons.account_balance_wallet_rounded,
                                          size: 18,
                                          color: color),
                                    ),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(children: [
                                            Flexible(
                                              child: Text(
                                                name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                            if (active) ...[
                                              const SizedBox(width: 6),
                                              ToneBadge('Aktif',
                                                  tone: 'success'),
                                            ],
                                          ]),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${a['accountNumber'] ?? 'Nomor belum tersedia'} · ${widget.hidden ? '••••••' : fmtMoney(a['saldo'])}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(Icons.chevron_right_rounded,
                                        size: 18,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant),
                                  ]),
                                ),
                              );
                            },
                          ),
          ),
        ]),
      ),
    );
  }
}
