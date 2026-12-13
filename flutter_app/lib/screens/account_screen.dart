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
import '../widgets/common.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  List<Map<String, dynamic>>? _list;
  bool _loading = false;
  Object? _error;
  String _search = '';
  int _shown = 30;
  bool _onlyActive = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await AppStore.instance.load(force: true);
      if (!mounted) return;
      setState(() {
        _list = list;
        _shown = 30;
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

  List<Map<String, dynamic>> get _rows {
    // Bila endpoint daftar gagal tetapi ada kantong aktif (dari snapshot),
    // tampilkan kantong itu supaya layar tidak kosong melompong.
    final items = (_list ?? []).isEmpty
        ? [
            if (AppStore.instance.activeAccount != null)
              AppStore.instance.activeAccount!,
          ]
        : _list!;
    final q = _search.trim().toLowerCase();
    return items.where((a) {
      if (_onlyActive &&
          toNum(a['id'])?.toInt() != AppStore.instance.activeAccountId) {
        return false;
      }
      if (q.isEmpty) return true;
      return ['name', 'accountNumber', 'description']
          .any((k) => '${a[k] ?? ''}'.toLowerCase().contains(q));
    }).toList();
  }

  num get _totalSaldo =>
      (_list ?? []).fold<num>(0, (s, a) => s + (toNum(a['saldo']) ?? 0));

  Future<void> _openCreate() async {
    final name = TextEditingController();
    final description = TextEditingController();
    final accountType = TextEditingController();
    var activation = 1;

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => _FormDialog(
        title: 'Buat Kantong',
        subtitle: 'Nomor rekening dibentuk otomatis oleh server.',
        submitLabel: 'Buat kantong',
        note:
            'Saldo awal dihitung server. Pilih nama, tipe, dan status kantong.',
        children: [
          TextField(
            controller: name,
            decoration: const InputDecoration(
              labelText: 'Nama kantong *',
              hintText: 'Contoh: Dompet Utama',
              prefixIcon: Icon(Icons.wallet_outlined, size: 19),
            ),
            textCapitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 10),
          TextField(
            controller: description,
            decoration: const InputDecoration(
              labelText: 'Deskripsi',
              hintText: 'Untuk kebutuhan harian',
              prefixIcon: Icon(Icons.notes_rounded, size: 19),
            ),
            maxLines: 2,
          ),
          const SizedBox(height: 10),
          TextField(
            controller: accountType,
            decoration: const InputDecoration(
              labelText: 'Tipe akun *',
              hintText: '85',
              helperText: 'Angka tipe dari backend (mis. 85)',
              helperMaxLines: 3,
              prefixIcon: Icon(Icons.tag_rounded, size: 19),
            ),
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 10),
          _ActivationField(value: activation, onChanged: (v) => activation = v),
        ],
      ),
    );
    if (ok != true) return;
    if (name.text.trim().isEmpty || accountType.text.trim().isEmpty) {
      _snack('Nama dan tipe akun wajib diisi.', error: true);
      return;
    }
    try {
      await api.createAkun({
        'name': name.text,
        'description': description.text,
        'accountType': accountType.text,
        'activationType': activation,
      });
      _snack('Kantong "${name.text}" dibuat.');
      _reload();
    } on Object catch (e) {
      _snack(safeErrorText(e), error: true);
    }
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

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => _FormDialog(
        title: 'Ubah Kantong',
        subtitle: diagnosticsAllowed
            ? 'Perubahan membuat revisi baru di backend.'
            : 'Perbarui informasi kantong Anda.',
        submitLabel: 'Simpan',
        note: kNotes['akunUpdateNote'],
        children: [
          TextField(
            controller: name,
            decoration: const InputDecoration(
              labelText: 'Nama kantong *',
              prefixIcon: Icon(Icons.wallet_outlined, size: 19),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: description,
            decoration: const InputDecoration(
              labelText: 'Deskripsi',
              prefixIcon: Icon(Icons.notes_rounded, size: 19),
            ),
            maxLines: 2,
          ),
          const SizedBox(height: 10),
          _ActivationField(value: activation, onChanged: (v) => activation = v),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest
                  .withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: KvList(dense: true, pairs: [
              ('Saldo', hidden ? 'Disembunyikan' : fmtMoney(fresh['saldo'])),
              ('No. rekening', '${fresh['accountNumber'] ?? 'Belum ada'}'),
            ]),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await api.updateAkun(fresh, {
        'name': name.text,
        'description': description.text,
        'activationType': activation,
      });
      _snack('Kantong diperbarui.');
      _reload();
    } on Object catch (e) {
      _snack(safeErrorText(e), error: true);
    }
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
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${fresh['name'] ?? 'Kantong'}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            KvList(pairs: [
              ('No. rekening', '${fresh['accountNumber'] ?? 'Belum ada'}'),
              ('Deskripsi', '${fresh['description'] ?? 'Belum ada'}'),
              ('Tipe akun', '${fresh['accountType']}'),
              ('Status', activationLabel(fresh['identActivationType'])),
              ('Saldo', hidden ? 'Disembunyikan' : fmtMoney(fresh['saldo'])),
              ('Efektif', fmtDateTime(effectiveDate(fresh))),
            ]),
            const SizedBox(height: 10),
            if (!hidden) RawJsonSection(value: fresh),
          ]),
        ),
        actions: [
          if (AccessStore.instance.can('akun', 'initiate'))
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _openEdit(fresh);
              },
              child: const Text('Ubah'),
            ),
          FilledButton(
            onPressed: () {
              final id = toNum(fresh['id'])?.toInt();
              if (id != null) AppStore.instance.setActiveAccount(id);
              Navigator.pop(context);
              _snack('Kantong aktif: ${fresh['name'] ?? 'Kantong'}');
            },
            child: const Text('Pakai kantong'),
          ),
        ],
      ),
    );
  }

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(safeErrorText(message),
          style: error
              ? TextStyle(color: Theme.of(context).colorScheme.onError)
              : null),
      backgroundColor: error ? Theme.of(context).colorScheme.error : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final hidden = BalancePrivacy.hidden(context);
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          PageHeader(
            title: 'Kantong Saya',
            subtitle: 'Kelola kantong dan rekening Anda.',
            actions: [
              FilledButton.icon(
                onPressed: AccessStore.instance.can('akun', 'initiate')
                    ? _openCreate
                    : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Tambah'),
              ),
            ],
          ),
          if (_list != null) ...[
            HeroCard(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Row(children: [
                    const Expanded(
                        child: Text('Total saldo terkelola',
                            style: TextStyle(
                                color: AppColors.heroMuted,
                                fontSize: 12,
                                fontWeight: FontWeight.w600))),
                    const BalanceToggle(),
                  ]),
                  const SizedBox(height: 16),
                  Text(hidden ? '••••••••' : fmtMoney(_totalSaldo, wrap: true),
                      semanticsLabel: hidden
                          ? 'Saldo disembunyikan'
                          : fmtMoney(_totalSaldo),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 30,
                          height: 1.2,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text('Total dari ${_list!.length} kantong',
                      style: const TextStyle(
                          color: AppColors.heroMuted, fontSize: 12)),
                ])),
            const SizedBox(height: 20),
          ],
          Row(children: [
            Expanded(
              child: ListSearchField(
                label: 'Cari kantong',
                hint: 'Nama atau nomor rekening',
                onChanged: (v) => setState(() {
                  _search = v;
                  _shown = 30;
                }),
              ),
            ),
            const SizedBox(width: 8),
            _ToggleIcon(
              active: _onlyActive,
              icon: Icons.filter_alt_outlined,
              activeIcon: Icons.filter_alt_rounded,
              onTap: () => setState(() {
                _onlyActive = !_onlyActive;
                _shown = 30;
              }),
              tooltip: 'Hanya kantong aktif',
            ),
          ]),
          const SizedBox(height: 14),
          WithLoading(
            loading: _loading,
            error: _error,
            errorHint: _error is ApiError ? (_error as ApiError).hint : null,
            onRetry: _reload,
            text: 'Memuat kantong…',
            child: rows.isEmpty
                ? AppCard(
                    child: EmptyState(
                      icon: Icons.wallet_outlined,
                      text: (_list ?? []).isEmpty
                          ? 'Belum ada kantong'
                          : 'Tidak ada kantong yang cocok',
                      hint: (_list ?? []).isEmpty
                          ? 'Tambahkan kantong untuk mulai mencatat keuangan Anda.'
                          : 'Ubah kata kunci atau matikan filter.',
                      action: (_list ?? []).isEmpty
                          ? OutlinedButton.icon(
                              onPressed: _reload,
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Muat ulang'),
                            )
                          : null,
                    ),
                  )
                : Column(children: [
                    for (var i = 0; i < rows.length && i < _shown; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 11),
                        child: _WalletCard(
                          account: rows[i],
                          active: toNum(rows[i]['id'])?.toInt() ==
                              AppStore.instance.activeAccountId,
                          onTap: () => _openDetail(rows[i]),
                          onUse: () {
                            final id = toNum(rows[i]['id'])?.toInt();
                            if (id != null) {
                              AppStore.instance.setActiveAccount(id);
                              _snack(
                                  'Kantong aktif: ${rows[i]['name'] ?? 'Kantong'}');
                            }
                          },
                          onEdit: () => _openEdit(rows[i]),
                        ),
                      ),
                    if (rows.length > _shown)
                      OutlinedButton(
                          onPressed: () => setState(() => _shown += 30),
                          child: const Text('Tampilkan 30 lainnya')),
                  ]),
          ),
        ],
      ),
    );
  }
}

class _WalletCard extends StatelessWidget {
  final Map<String, dynamic> account;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onUse;
  final VoidCallback onEdit;

  const _WalletCard({
    required this.account,
    required this.active,
    required this.onTap,
    required this.onUse,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final name = '${account['name'] ?? '(tanpa nama)'}';
    final number = '${account['accountNumber'] ?? 'Nomor belum tersedia'}';
    final description = '${account['description'] ?? ''}';
    final status = toNum(account['identActivationType']);
    final hidden = BalancePrivacy.hidden(context);

    final foreground = Theme.of(context).colorScheme.onSurface;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.account_balance_wallet_rounded,
                size: 20,
                color: Theme.of(context).colorScheme.onPrimaryContainer),
          ),
          const SizedBox(width: 10),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.family,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: foreground,
                ),
              ),
              Text(
                number,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ]),
          ),
          if (active)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text(
                'Dipilih',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
              ),
            ),
          PopupMenuButton<String>(
            tooltip: 'Kelola $name',
            icon: Icon(Icons.more_vert_rounded,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                size: 20),
            padding: EdgeInsets.zero,
            onSelected: (v) {
              if (v == 'use') onUse();
              if (v == 'edit') onEdit();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                  value: 'use', child: Text('Pakai kantong ini')),
              if (AccessStore.instance.can('akun', 'initiate'))
                const PopupMenuItem(value: 'edit', child: Text('Ubah')),
            ],
          ),
        ]),
        const SizedBox(height: 20),
        Text('Saldo kantong', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        Text(
          hidden ? '••••••' : fmtMoney(account['saldo'], wrap: true),
          semanticsLabel:
              hidden ? 'Saldo disembunyikan' : fmtMoney(account['saldo']),
          style: TextStyle(
            fontFamily: AppTypography.family,
            fontSize: 23,
            height: 1.1,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            color: foreground,
          ),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
              child: Text(
            description.isEmpty ? 'Kantong keuangan' : description,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: AppTypography.family,
              fontSize: 12,
              letterSpacing: 0.3,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          )),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(
              status == 1 ? 'Aktif' : 'Status $status',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              ),
            ),
          ),
        ]),
      ]),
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
      value: kActivationLabels.containsKey(_value) ? _value : null,
      decoration: const InputDecoration(
        labelText: 'Status',
        prefixIcon: Icon(Icons.verified_user_outlined, size: 19),
      ),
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

class _ToggleIcon extends StatelessWidget {
  final bool active;
  final IconData icon;
  final IconData activeIcon;
  final VoidCallback onTap;
  final String tooltip;
  const _ToggleIcon({
    required this.active,
    required this.icon,
    required this.activeIcon,
    required this.onTap,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color:
                active ? primary.withValues(alpha: 0.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: active
                  ? primary.withValues(alpha: 0.45)
                  : Theme.of(context).dividerColor,
            ),
          ),
          child: Icon(active ? activeIcon : icon,
              size: 20, color: active ? primary : null),
        ),
      ),
    );
  }
}

class _FormDialog extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String submitLabel;
  final String? note;
  final List<Widget> children;
  const _FormDialog({
    required this.title,
    required this.submitLabel,
    required this.children,
    this.subtitle,
    this.note,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child:
                Text(subtitle!, style: Theme.of(context).textTheme.labelSmall),
          ),
      ]),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (note != null) Callout(tone: 'info', text: note!),
            ...children,
          ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal')),
        FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(submitLabel)),
      ],
    );
  }
}
