/// Kategori mengikuti kantong aktif: category_type 1 pemasukan, 2 pengeluaran.
library;

import 'package:flutter/material.dart';

import '../service/diagnostics.dart';

import '../config.dart';
import '../service/access_store.dart';
import '../service/api.dart';
import '../store/app_store.dart';
import '../theme.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart';
import '../util/list_page.dart';
import '../widgets/account_picker.dart';
import '../widgets/app_sheet.dart';
import '../widgets/brand.dart' show MenuIcon;
import '../widgets/common.dart';
import '../widgets/paged_rows.dart';
import '../widgets/category_selector.dart' show categoryIcon;

class KategoriScreen extends StatefulWidget {
  const KategoriScreen({super.key});

  @override
  State<KategoriScreen> createState() => _KategoriScreenState();
}

class _KategoriScreenState extends State<KategoriScreen> {
  GateState _gate = const GateState(status: GateStatus.loading);
  late final _list = PagedList((page) => api.pageKategori(
      '${_gate.account?['id']}',
      search: _search,
      type: _filterType,
      page: page))
    ..addListener(_changed);

  /// Jumlah seluruh kategori per arah, tidak tergantung filter layar.
  int _income = 0, _expense = 0;
  String _search = '';
  String _filterType = '';

  @override
  void initState() {
    super.initState();
    _evaluate();
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _evaluate() async {
    setState(() => _gate = const GateState(status: GateStatus.loading));
    final gate = await AppStore.instance.evaluateGate();
    if (!mounted) return;
    setState(() => _gate = gate);
    if (gate.status == GateStatus.ready && gate.account != null) {
      await _load();
    }
  }

  Future<void> _load() => Future.wait([_list.reload(), _loadCounts()]);

  Future<void> _loadCounts() async {
    final id = '${_gate.account?['id']}';
    try {
      final counts = await Future.wait([
        for (final type in ['1', '2'])
          api.pageKategori(id, type: type, limit: 1)
      ]);
      if (!mounted) return;
      setState(() {
        _income = counts[0].total;
        _expense = counts[1].total;
      });
    } on Object catch (_) {
      /* daftar menampilkan kegagalan yang sama */
    }
  }

  Map<String, int> get _nameCounts {
    final map = <String, int>{};
    for (final c in _list.rows) {
      final k = '${c['category_name'] ?? '(tanpa nama)'}';
      map[k] = (map[k] ?? 0) + 1;
    }
    return map;
  }

  Future<void> _openForm({Map<String, dynamic>? row}) async {
    final account = _gate.account;
    if (account == null) return;
    final name = TextEditingController(text: '${row?['category_name'] ?? ''}');
    var type = toNum(row?['category_type'])?.toInt() ?? 1;

    final id = account['id'];
    final saved = await showFormSheet(context,
        title: row == null ? 'Buat kategori' : 'Ubah kategori',
        note: row != null && diagnosticsAllowed
            ? kNotes['categoryImmutables']!
            : null,
        submitLabel: row == null ? 'Buat' : 'Simpan',
        children: [
          StatefulBuilder(
            builder: (context, update) => CashDirectionSelector(
              value: type,
              onChanged: (v) => update(() => type = v),
            ),
          ),
          TextFormField(
              controller: name,
              validator: requiredField('Isi nama kategori.'),
              decoration: const InputDecoration(
                  labelText: 'Nama kategori *', hintText: 'Makanan & minuman'),
              textCapitalization: TextCapitalization.sentences)
        ], onSubmit: () async {
      final values = {
        'category_name': name.text.trim(),
        'category_type': type,
        'akunKeuangan': {'id': id},
      };
      if (row == null) {
        await api.createKategori(values);
      } else {
        await api.updateKategori({'id': row['id'], ...values});
      }
      return true;
    });
    if (!saved) return;
    AppStore.instance.invalidateData('$id');
    _snack(row == null
        ? 'Kategori "${name.text}" dibuat.'
        : 'Kategori diperbarui.');
    if (mounted) _load();
  }

  Future<void> _openDetail(Map<String, dynamic> row) async {
    Map<String, dynamic> fresh = row;
    try {
      final detail =
          await api.getKategori('${_gate.account?['id']}', '${row['id']}');
      if (detail != null) fresh = detail;
    } catch (_) {}
    if (!mounted) return;
    final canEdit = AccessStore.instance.can('kategori', 'initiate');
    await showDetailSheet(context,
        title: 'Detail kategori',
        name: '${fresh['category_name'] ?? 'Kategori'}',
        pairs: [
          ('Arah', Cfg.directionLabel(fresh['category_type'])),
          ('Dibuat', fmtDateTime(fresh['createdDate'])),
          ('Diperbarui', fmtDateTime(fresh['updatedDate'])),
        ],
        raw: fresh,
        destructive: canEdit ? ('Hapus', () => _delete(fresh)) : null,
        primary: canEdit
            ? (
                'Ubah',
                () => _openForm(row: fresh),
              )
            : null);
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    final deleted = await confirmDelete(context,
        title: 'Hapus kategori?',
        message: 'Kategori “${row['category_name'] ?? '-'}” akan dihapus.',
        inUse: 'Kategori masih dipakai transaksi. '
            'Hapus atau pindahkan transaksinya dulu.',
        delete: () => api.deleteKategori('${row['id']}'));
    if (!deleted) return;
    AppStore.instance.invalidateData('${_gate.account?['id']}');
    _snack('Kategori dihapus.');
    if (mounted) await _load();
  }

  void _snack(String message, {bool error = false}) {
    if (mounted) showSnack(context, message, error: error);
  }

  @override
  Widget build(BuildContext context) {
    if (_gate.status == GateStatus.loading) {
      return const ScreenLoading(text: 'Memeriksa kantong…');
    }
    if (_gate.status == GateStatus.noAccounts ||
        _gate.status == GateStatus.gate) {
      return AccountGateView(
        gate: _gate,
        onResolved: _evaluate,
        subtitle: _gate.status == GateStatus.noAccounts
            ? 'Kategori melekat pada satu kantong. Buat kantong lebih dulu.'
            : 'Kategori melekat pada satu kantong. Pilih kantong untuk melanjutkan.',
      );
    }

    final duplicates = _nameCounts.entries.where((e) => e.value > 1).toList();
    final rows = _list.rows;
    final filtered = _search.trim().isNotEmpty || _filterType.isNotEmpty;

    return RefreshIndicator(
      onRefresh: () async {
        AppStore.instance.refresh();
        await _evaluate();
      },
      child: ListView(padding: kScreenPadding, children: [
        PageHeader(
            title: 'Kategori',
            subtitle: _list.loaded
                ? '${_income + _expense} kategori di kantong ini'
                : null,
            actions: [
              FilledButton.icon(
                  onPressed: AccessStore.instance.can('kategori', 'initiate')
                      ? () => _openForm()
                      : null,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Tambah'))
            ]),
        ListSearchField(
            label: 'Cari kategori',
            hint: 'Nama kategori',
            onChanged: (v) {
              setState(() => _search = v);
              _list.searchChanged(v);
            }),
        const SizedBox(height: AppSpace.sm),
        FilterChips(
            options: {
              '': 'Semua',
              '1': _income > 0 ? 'Pemasukan ($_income)' : 'Pemasukan',
              '2': _expense > 0 ? 'Pengeluaran ($_expense)' : 'Pengeluaran'
            },
            selected: _filterType,
            onSelected: (v) {
              setState(() => _filterType = v);
              _list.reload();
            }),
        if (duplicates.isNotEmpty) ...[
          const SizedBox(height: 8),
          Callout(
              tone: 'warn',
              text:
                  'Ada ${duplicates.length} nama kategori dipakai lebih dari sekali '
                  '(${duplicates.take(3).map((e) => '"${e.key}" ×${e.value}').join(', ')}'
                  '${duplicates.length > 3 ? ', …' : ''}). Gunakan nama yang berbeda agar kategori mudah dikenali.')
        ],
        const SizedBox(height: 12),
        PagedRows(
            list: _list,
            loadingText: 'Memuat kategori…',
            noun: 'kategori',
            empty: filtered
                ? const EmptyState(
                    icon: Icons.search_off_rounded,
                    text: 'Tidak ada kategori yang cocok',
                    hint: 'Ubah kata kunci atau filter.')
                : EmptyState(
                    text: 'Belum ada kategori di kantong ini',
                    hint: 'Buat kategori agar transaksi bisa dikelompokkan.',
                    action: AccessStore.instance.can('kategori', 'initiate')
                        ? FilledButton(
                            onPressed: () => _openForm(),
                            child: const Text('Buat kategori'))
                        : null),
            builder: (i) {
              final name = '${rows[i]['category_name'] ?? '-'}';
              final income = toNum(rows[i]['category_type']) == 1;
              final count = _nameCounts[name] ?? 1;
              return AppRow(
                  onTap: () => _openDetail(rows[i]),
                  leading: MenuIcon(
                      icon: categoryIcon(name, income: income),
                      color: toneColor(context, income ? 'income' : 'expense')),
                  title: name,
                  badge: count > 1 ? ToneBadge('$count×', tone: 'warn') : null,
                  subtitle: income ? 'Pemasukan' : 'Pengeluaran');
            }),
      ]),
    );
  }
}
