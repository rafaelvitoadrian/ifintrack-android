/// screens/account_screen.dart - "Kantong" mengikuti showcase Fintrack:
/// kartu dompet berwarna (gradient per kantong), pencarian, dan aksi
/// buat/ubah/detail/pakai.
///
/// Aturan backend dipertahankan dari versi web:
///   - edit WAJIB freshAkun() dulu (lifecycleEntity.identEntity harus benar);
///   - saldo read-only (dipaksa server); accountType wajib saat create;
///   - create TIDAK boleh mengirim lifecycleEntity.identEntity.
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

  /// Gradient kartu dompet, diputar per indeks (gaya showcase).
  static const _walletGradients = <LinearGradient>[
    LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF1C5C43), Color(0xFF154734)],
    ),
    LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFFF6B93B), Color(0xFFDA6D09)],
    ),
    LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF2A6F94), Color(0xFF154466)],
    ),
    LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF3C4A56), Color(0xFF1B242B)],
    ),
    LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF7A5AF8), Color(0xFF4B32C3)],
    ),
  ];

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
      return [
        'name',
        'accountNumber',
        if (diagnosticsAllowed) 'id',
        'description'
      ].any((k) => '${a[k] ?? ''}'.toLowerCase().contains(q));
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
              ('Saldo (read-only)', fmtMoney(fresh['saldo'])),
              ('No. rekening', '${fresh['accountNumber'] ?? '—'}'),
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
    } catch (_) {/* fallback ke data list */}
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${fresh['name'] ?? 'Kantong'}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            KvList(pairs: [
              ('ID', '${fresh['id']}'),
              ('No. rekening', '${fresh['accountNumber'] ?? '—'}'),
              ('Deskripsi', '${fresh['description'] ?? '—'}'),
              ('Tipe akun', '${fresh['accountType']}'),
              ('Status', activationLabel(fresh['identActivationType'])),
              ('Saldo', fmtMoney(fresh['saldo'])),
              ('Efektif', fmtDateTime(effectiveDate(fresh))),
              ('identRevision', '${fresh['identRevision']}'),
              (
                'identMaster',
                fresh['identMaster'] == null
                    ? 'master'
                    : '${fresh['identMaster']}'
              ),
            ]),
            const SizedBox(height: 10),
            RawJsonSection(value: fresh),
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
      content: Text(safeErrorText(message)),
      backgroundColor: error ? AppColors.expense : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          PageHeader(
            title: 'Kantong Saya',
            subtitle:
                '${(_list ?? []).length} kantong · total ${fmtMoney(_totalSaldo)}',
            actions: [
              FilledButton.icon(
                onPressed: AccessStore.instance.can('akun', 'initiate')
                    ? _openCreate
                    : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Kantong'),
              ),
            ],
          ),

          // Pencarian + filter
          Row(children: [
            Expanded(
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'Cari kantong…',
                  prefixIcon: Icon(Icons.search_rounded, size: 19),
                ),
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
                          ? 'Daftar kantong tidak bisa dimuat'
                          : 'Tidak ada kantong yang cocok',
                      hint: (_list ?? []).isEmpty
                          ? 'Endpoint daftar akun sedang bermasalah. Kantong aktif yang '
                              'sudah dipilih tetap bisa dipakai lewat tab Transaksi, '
                              'Analitik, dan Beranda.'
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
                          gradient:
                              _walletGradients[i % _walletGradients.length],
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

/// Kartu dompet berwarna (gaya showcase "Dompet Utama / Tabungan / Investasi").
class _WalletCard extends StatelessWidget {
  final Map<String, dynamic> account;
  final LinearGradient gradient;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onUse;
  final VoidCallback onEdit;

  const _WalletCard({
    required this.account,
    required this.gradient,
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

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.xl),
      onTap: onTap,
      child: HeroCard(
        gradient: gradient,
        padding: const EdgeInsets.fromLTRB(16, 15, 12, 15),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.account_balance_wallet_rounded,
                  size: 18, color: Colors.white),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      description.isEmpty ? 'Kantong keuangan' : description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Colors.white.withValues(alpha: 0.78),
                      ),
                    ),
                  ]),
            ),
            if (active)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: const Text(
                  'AKTIF',
                  style: TextStyle(
                    fontSize: 9,
                    letterSpacing: 0.6,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_horiz_rounded,
                  color: Colors.white.withValues(alpha: 0.9), size: 20),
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
          const SizedBox(height: 14),
          FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                fmtMoney(account['saldo']),
                style: const TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 23,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                  color: Colors.white,
                ),
              )),
          const SizedBox(height: 10),
          Row(children: [
            Icon(Icons.credit_card_rounded,
                size: 12, color: Colors.white.withValues(alpha: 0.75)),
            const SizedBox(width: 5),
            Expanded(
                child: Text(
              number,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 10.5,
                letterSpacing: 0.3,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            )),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
              child: Text(
                status == 1 ? 'Aktif' : 'Status $status',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.95),
                ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Dropdown status aktivasi (1/2/4/5).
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
      value: _value,
      decoration: const InputDecoration(
        labelText: 'Status',
        prefixIcon: Icon(Icons.verified_user_outlined, size: 19),
      ),
      borderRadius: BorderRadius.circular(AppRadius.md),
      items: [
        for (final l in kActivationLabels)
          DropdownMenuItem(
            value: activationValue(l),
            child: Text(l, style: const TextStyle(fontSize: 13)),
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

/// Dialog form dengan header + catatan backend.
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
