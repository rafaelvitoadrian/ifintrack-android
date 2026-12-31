/// Edit mengambil revisi terbaru; saldo dan nomor rekening ditentukan server.
/// Create memerlukan accountType dan tidak membawa lifecycleEntity.identEntity.
library;

import 'package:flutter/material.dart';

import '../service/diagnostics.dart';

import '../config.dart';
import '../service/access_store.dart';
import '../service/api.dart';
import '../service/api_error.dart';
import '../store/app_store.dart';
import '../theme.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart';
import '../util/list_page.dart';
import '../widgets/app_sheet.dart';
import '../widgets/balance_card.dart' show HeroAmount;
import '../widgets/brand.dart' show MenuIcon;
import '../widgets/common.dart';
import '../widgets/paged_rows.dart';
import '../widgets/transfer_sheet.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  late final _list = PagedList(_fetch)..addListener(_changed);
  String _search = '';
  bool _onlyActive = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  /// Halaman pertama tanpa pencarian sekaligus menyegarkan [AppStore], sumber
  /// total saldo dan kantong aktif di layar lain.
  Future<ListPage> _fetch(int page) async {
    if (page > 1 || _search.trim().isNotEmpty) {
      return api.pageAkun(search: _search, page: page);
    }
    final store = AppStore.instance;
    final rows = await store.load(force: true);
    return ListPage(rows, store.accountsTotal);
  }

  /// Setelah kantong berubah, total saldo ikut dibaca ulang walau sedang mencari.
  Future<void> _reload() async {
    if (_search.trim().isNotEmpty) {
      await AppStore.instance.load(force: true).catchError((_) => <JsonRow>[]);
    }
    await _list.reload();
  }

  List<Map<String, dynamic>> get _rows {
    // Kantong aktif tetap tampil bila daftar kosong atau saat filternya menyala.
    final active = AppStore.instance.activeAccount;
    if (active == null || !(_onlyActive || _list.rows.isEmpty)) {
      return _onlyActive ? const [] : _list.rows;
    }
    return matchesSearch(_search,
            [active['name'], active['accountNumber'], active['description']])
        ? [active]
        : const [];
  }

  Future<void> _openCreate() async {
    final name = TextEditingController();
    final description = TextEditingController();
    final accountType = TextEditingController();
    var activation = 1;

    final created = await showFormSheet(context,
        title: 'Buat kantong',
        note: 'Saldo awal dan nomor rekening ditentukan server.',
        submitLabel: 'Buat kantong',
        children: [
          TextFormField(
              controller: name,
              validator: requiredField('Isi nama kantong.'),
              decoration: const InputDecoration(
                  labelText: 'Nama kantong *', hintText: 'Dompet utama'),
              textCapitalization: TextCapitalization.sentences),
          TextFormField(
            controller: accountType,
            validator: requiredField('Isi tipe akun.'),
            decoration: const InputDecoration(
                labelText: 'Tipe akun *',
                helperText: 'Angka tipe dari server, misalnya 85',
                helperMaxLines: 3),
            keyboardType: TextInputType.number,
          ),
          TextField(
              controller: description,
              decoration: const InputDecoration(
                  labelText: 'Deskripsi', hintText: 'Untuk kebutuhan harian'),
              maxLines: 2),
          _ActivationField(value: activation, onChanged: (v) => activation = v),
        ], onSubmit: () async {
      await api.createAkun({
        'name': name.text,
        'description': description.text,
        'accountType': accountType.text,
        'activationType': activation,
      });
      return true;
    });
    if (!created) return;
    _snack('Kantong "${name.text}" dibuat.');
    _reload();
  }

  Future<void> _openEdit(Map<String, dynamic> row) async {
    Map<String, dynamic> fresh;
    try {
      fresh = await api.freshAkun('${row['id']}');
    } on Object catch (e) {
      _snack(safeErrorText(e), error: true);
      return;
    }
    final name = TextEditingController(text: '${fresh['name'] ?? ''}');
    final description =
        TextEditingController(text: '${fresh['description'] ?? ''}');
    var activation = toNum(fresh['identActivationType'])?.toInt() ?? 1;
    if (!mounted) return;
    final hidden = BalancePrivacy.hidden(context);

    final saved = await showFormSheet(context,
        title: 'Ubah kantong',
        subtitle: '${fresh['accountNumber'] ?? 'Nomor belum tersedia'} · '
            '${hidden ? 'Saldo disembunyikan' : fmtMoney(fresh['saldo'])}',
        submitLabel: 'Simpan',
        children: [
          TextFormField(
            controller: name,
            validator: requiredField('Isi nama kantong.'),
            decoration: const InputDecoration(labelText: 'Nama kantong *'),
          ),
          TextField(
            controller: description,
            decoration: const InputDecoration(labelText: 'Deskripsi'),
            maxLines: 2,
          ),
          _ActivationField(value: activation, onChanged: (v) => activation = v)
        ], onSubmit: () async {
      await api.updateAkun(fresh, {
        'name': name.text,
        'description': description.text,
        'activationType': activation,
      });
      return true;
    });
    if (!saved) return;
    _snack('Kantong diperbarui.');
    _reload();
  }

  Future<void> _openDetail(Map<String, dynamic> row) async {
    Map<String, dynamic> fresh = row;
    try {
      final detail = await api.getAkun('${row['id']}');
      if (detail != null) fresh = detail;
    } catch (_) {
      /* fallback ke data list */
    }
    if (!mounted) return;
    final hidden = BalancePrivacy.hidden(context);
    await showDetailSheet(context,
        title: 'Detail kantong',
        name: '${fresh['name'] ?? 'Kantong'}',
        amount: hidden ? 'Disembunyikan' : fmtMoney(fresh['saldo']),
        pairs: [
          ('No. rekening', '${fresh['accountNumber'] ?? 'Belum ada'}'),
          if ('${fresh['description'] ?? ''}'.isNotEmpty)
            ('Deskripsi', '${fresh['description']}'),
          ('Tipe akun', '${fresh['accountType']}'),
          ('Status', activationLabel(fresh['identActivationType'])),
          ('Efektif', fmtDateTime(effectiveDate(fresh)))
        ],
        raw: hidden ? null : fresh,
        secondary: AccessStore.instance.can('akun', 'initiate')
            ? ('Ubah', () => _openEdit(fresh))
            : null,
        primary: ('Pakai kantong', () => _use(fresh)));
  }

  Future<void> _transfer({Object? from}) async {
    final saved =
        await showTransferSheet(context, from: toNum(from)?.toInt());
    if (saved && mounted) await _reload();
  }

  void _use(Map<String, dynamic> account) {
    final id = toNum(account['id'])?.toInt();
    if (id == null) return;
    AppStore.instance.setActiveAccount(id, account: account);
    _snack('Kantong aktif: ${account['name'] ?? 'Kantong'}');
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    final id = '${row['id']}';
    final deleted = await confirmDelete(context,
        title: 'Hapus kantong?',
        message: 'Kantong “${row['name'] ?? 'tanpa nama'}” akan dihapus.',
        inUse: 'Kantong masih berisi kategori atau transaksi. '
            'Hapus semua isinya dulu.',
        delete: () => api.deleteAkun(id));
    if (!deleted) return;
    if (toNum(id)?.toInt() == AppStore.instance.activeAccountId) {
      AppStore.instance.setActiveAccount(null);
    }
    AppStore.instance.invalidateData(id);
    _snack('Kantong dihapus.');
    if (mounted) await _reload();
  }

  void _snack(String message, {bool error = false}) {
    if (mounted) showSnack(context, message, error: error);
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final balance = AppStore.instance.totalBalance;
    final searching = _search.trim().isNotEmpty || _onlyActive;
    return RefreshIndicator(
        onRefresh: _reload,
        child: ListView(padding: kScreenPadding, children: [
          PageHeader(title: 'Kantong saya', actions: [
            if (canTransfer)
              IconButton(
                  tooltip: 'Transfer antar kantong',
                  onPressed: _transfer,
                  icon: const Icon(Icons.swap_horiz_rounded)),
            FilledButton.icon(
                onPressed: AccessStore.instance.can('akun', 'initiate')
                    ? _openCreate
                    : null,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Tambah'))
          ]),
          if (_list.loaded) ...[
            HeroCard(
                child: HeroAmount(
                    label:
                        'Total dari ${AppStore.instance.accountsTotal} kantong',
                    amount: balance)),
            const SizedBox(height: AppSpace.xl)
          ],
          Row(children: [
            Expanded(
                child: ListSearchField(
                    label: 'Cari kantong',
                    hint: 'Nama atau nomor rekening',
                    onChanged: (v) {
                      setState(() => _search = v);
                      _list.searchChanged(v);
                    })),
            const SizedBox(width: 8),
            IconButton(
                tooltip: 'Hanya kantong aktif',
                isSelected: _onlyActive,
                onPressed: () => setState(() => _onlyActive = !_onlyActive),
                icon: const Icon(Icons.filter_alt_outlined),
                selectedIcon: Icon(Icons.filter_alt_rounded,
                    color: Theme.of(context).colorScheme.primary))
          ]),
          const SizedBox(height: AppSpace.md),
          PagedRows(
              list: _list,
              rows: rows,
              errorHint: _list.error is ApiError
                  ? (_list.error as ApiError).hint
                  : null,
              loadingText: 'Memuat kantong…',
              noun: 'kantong',
              empty: searching
                  ? const EmptyState(
                      icon: Icons.search_off_rounded,
                      text: 'Tidak ada kantong yang cocok',
                      hint: 'Ubah kata kunci atau matikan filter.')
                  : EmptyState(
                      text: 'Belum ada kantong',
                      hint:
                          'Tambahkan kantong untuk mulai mencatat keuangan Anda.',
                      action: OutlinedButton(
                          onPressed: _reload, child: const Text('Muat ulang'))),
              builder: (i) => _WalletRow(
                  account: rows[i],
                  active: toNum(rows[i]['id'])?.toInt() ==
                      AppStore.instance.activeAccountId,
                  onTap: () => _openDetail(rows[i]),
                  onUse: () => _use(rows[i]),
                  onTransfer: canTransfer
                      ? () => _transfer(from: rows[i]['id'])
                      : null,
                  onEdit: () => _openEdit(rows[i]),
                  onDelete: () => _delete(rows[i])))
        ]));
  }
}

class _WalletRow extends StatelessWidget {
  final Map<String, dynamic> account;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onUse;
  final VoidCallback? onTransfer;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _WalletRow({
    required this.account,
    required this.active,
    required this.onTap,
    required this.onUse,
    required this.onTransfer,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = '${account['name'] ?? '(tanpa nama)'}';
    final number = '${account['accountNumber'] ?? 'Nomor belum tersedia'}';
    // Status hanya disebut bila bukan keadaan biasa.
    final status = toNum(account['identActivationType']) == 1
        ? null
        : activationLabel(account['identActivationType']);
    final hidden = BalancePrivacy.hidden(context);

    return AppRow(
      onTap: onTap,
      leading: MenuIcon(
          icon: Icons.account_balance_wallet_outlined, color: scheme.primary),
      title: name,
      badge: active ? const ToneBadge('Dipilih', tone: 'success') : null,
      subtitle: [number, if (status != null) status].join(' · '),
      value: hidden ? '••••••' : fmtMoney(account['saldo'], wrap: true),
      valueSemantics:
          hidden ? 'Saldo disembunyikan' : fmtMoney(account['saldo']),
      trailing: PopupMenuButton<String>(
        tooltip: 'Kelola $name',
        icon: Icon(Icons.more_vert_rounded, color: scheme.onSurfaceVariant),
        onSelected: (v) {
          if (v == 'use') onUse();
          if (v == 'transfer') onTransfer!();
          if (v == 'edit') onEdit();
          if (v == 'delete') onDelete();
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'use', child: Text('Pakai kantong ini')),
          if (onTransfer != null)
            const PopupMenuItem(
                value: 'transfer', child: Text('Transfer dari sini')),
          if (AccessStore.instance.can('akun', 'initiate')) ...[
            const PopupMenuItem(value: 'edit', child: Text('Ubah')),
            PopupMenuItem(
                value: 'delete',
                child: Text('Hapus', style: TextStyle(color: scheme.error))),
          ],
        ],
      ),
    );
  }
}

class _ActivationField extends StatefulWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const _ActivationField({required this.value, required this.onChanged});

  @override
  State<_ActivationField> createState() => _ActivationFieldState();
}

class _ActivationFieldState extends State<_ActivationField> {
  late int _value = widget.value;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<int>(
      isExpanded: true,
      style: Theme.of(context).textTheme.bodyMedium,
      initialValue: kActivationLabels.containsKey(_value) ? _value : null,
      decoration: const InputDecoration(labelText: 'Status'),
      borderRadius: BorderRadius.circular(AppRadius.md),
      items: [
        for (final l in kActivationLabels.entries)
          DropdownMenuItem(
            value: l.key,
            child: Text(l.value),
          ),
      ],
      onChanged: (v) {
        if (v == null) return;
        setState(() => _value = v);
        widget.onChanged(v);
      },
    );
  }
}
