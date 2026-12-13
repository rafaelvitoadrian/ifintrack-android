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
import '../widgets/account_picker.dart';
import '../widgets/common.dart';
import '../widgets/category_selector.dart' show categoryIcon;

class KategoriScreen extends StatefulWidget {
  const KategoriScreen({super.key});

  @override
  State<KategoriScreen> createState() => _KategoriScreenState();
}

class _KategoriScreenState extends State<KategoriScreen> {
  GateState _gate = const GateState(status: GateStatus.loading);
  List<Map<String, dynamic>>? _list;
  bool _loading = false;
  Object? _error;
  String _search = '';
  int _shown = 30;
  String _filterType = '';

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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await AppStore.instance.loadKategori('${account['id']}');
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
    final items = _list ?? [];
    final q = _search.trim().toLowerCase();
    return items.where((c) {
      if (_filterType.isNotEmpty &&
          '${toNum(c['category_type'])?.toInt()}' != _filterType) {
        return false;
      }
      if (q.isEmpty) return true;
      return ['category_name']
          .any((k) => '${c[k] ?? ''}'.toLowerCase().contains(q));
    }).toList();
  }

  Map<String, int> get _nameCounts {
    final map = <String, int>{};
    for (final c in _list ?? []) {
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

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(row == null ? 'Buat Kategori' : 'Ubah Kategori'),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (row == null)
                const Callout(
                  tone: 'info',
                  text:
                      'Arah kategori: pemasukan (CREDIT) atau pengeluaran (DEBIT).',
                )
              else if (diagnosticsAllowed)
                Callout(tone: 'info', text: kNotes['categoryImmutables']!),
              TextField(
                controller: name,
                decoration: const InputDecoration(
                  labelText: 'Nama kategori *',
                  hintText: 'Contoh: Makanan & Minuman',
                  prefixIcon: Icon(Icons.sell_outlined, size: 19),
                ),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
              _TypeSelector(
                value: type,
                onChanged: (v) => type = v,
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal')),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(row == null ? 'Buat' : 'Simpan'),
          ),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    try {
      if (row == null) {
        await api.createKategori({
          'category_name': name.text.trim(),
          'category_type': type,
          'akunKeuangan': {'id': account['id']},
        });
        AppStore.instance.invalidateData('${account['id']}');
        _snack('Kategori "${name.text}" dibuat.');
      } else {
        await api.updateKategori({
          'id': row['id'],
          'category_name': name.text.trim(),
          'category_type': type,
          'akunKeuangan': {'id': account['id']},
        });
        AppStore.instance.invalidateData('${account['id']}');
        _snack('Kategori diperbarui.');
      }
      _load(account);
    } on Object catch (e) {
      _snack(safeErrorText(e), error: true);
    }
  }

  Future<void> _openDetail(Map<String, dynamic> row) async {
    Map<String, dynamic> fresh = row;
    try {
      final detail =
          await api.getKategori('${_gate.account?['id']}', '${row['id']}');
      if (detail != null) fresh = detail;
    } catch (_) {}
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${fresh['category_name'] ?? 'Kategori'}'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            KvList(pairs: [
              ('Arah', Cfg.directionLabel(fresh['category_type'])),
              ('Dibuat', fmtDateTime(fresh['createdDate'])),
              ('Diperbarui', fmtDateTime(fresh['updatedDate'])),
            ]),
            const SizedBox(height: 10),
            RawJsonSection(value: fresh),
          ]),
        ),
        actions: [
          if (AccessStore.instance.can('kategori', 'initiate'))
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _openForm(row: fresh);
              },
              child: const Text('Ubah'),
            ),
          FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Tutup')),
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
    if (_gate.status == GateStatus.loading) {
      return const WithLoading(
          loading: true, text: 'Memeriksa kantong…', child: SizedBox.shrink());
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

    final income =
        (_list ?? []).where((c) => toNum(c['category_type']) == 1).length;
    final expense =
        (_list ?? []).where((c) => toNum(c['category_type']) == 2).length;
    final duplicates = _nameCounts.entries.where((e) => e.value > 1).toList();
    final rows = _rows;

    return RefreshIndicator(
      onRefresh: () async {
        AppStore.instance.refresh();
        await _evaluate();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          PageHeader(
            title: 'Kategori',
            subtitle: '${(_list ?? []).length} kategori di kantong ini',
            actions: [
              FilledButton.icon(
                onPressed: AccessStore.instance.can('kategori', 'initiate')
                    ? () => _openForm()
                    : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Kategori'),
              ),
            ],
          ),
          Row(children: [
            Expanded(
              child: _CountCard(
                  label: 'Pemasukan', value: income, color: AppColors.income),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _CountCard(
                  label: 'Pengeluaran',
                  value: expense,
                  color: AppColors.expense),
            ),
          ]),
          const SizedBox(height: 14),
          TextField(
            decoration: const InputDecoration(
              labelText: 'Cari kategori',
              hintText: 'Nama kategori',
              prefixIcon: Icon(Icons.search_rounded, size: 19),
            ),
            onChanged: (v) => setState(() {
              _search = v;
              _shown = 30;
            }),
          ),
          const SizedBox(height: 10),
          FilterChips(
            options: const ['', '1', '2'],
            selected: _filterType,
            labels: const {'': 'Semua', '1': 'Pemasukan', '2': 'Pengeluaran'},
            onSelected: (v) => setState(() {
              _filterType = v;
              _shown = 30;
            }),
          ),
          if (duplicates.isNotEmpty) ...[
            const SizedBox(height: 8),
            Callout(
              tone: 'warn',
              text:
                  'Ada ${duplicates.length} nama kategori dipakai lebih dari sekali '
                  '(${duplicates.take(3).map((e) => '"${e.key}" ×${e.value}').join(', ')}'
                  '${duplicates.length > 3 ? ', …' : ''}). Gunakan nama yang berbeda agar kategori mudah dikenali.',
            ),
          ],
          const SizedBox(height: 12),
          WithLoading(
            loading: _loading,
            error: _error,
            onRetry: () => _load(_gate.account!),
            text: 'Memuat kategori…',
            child: rows.isEmpty
                ? AppCard(
                    child: EmptyState(
                      icon: Icons.category_outlined,
                      text: (_list ?? []).isNotEmpty
                          ? 'Tidak ada kategori yang cocok'
                          : 'Belum ada kategori di kantong ini',
                      hint: (_list ?? []).isNotEmpty
                          ? 'Ubah kata kunci atau filter.'
                          : 'Buat kategori agar transaksi bisa dikelompokkan.',
                      action: (_list ?? []).isEmpty
                          ? FilledButton.icon(
                              onPressed: AccessStore.instance
                                      .can('kategori', 'initiate')
                                  ? () => _openForm()
                                  : null,
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Buat kategori'),
                            )
                          : null,
                    ),
                  )
                : Column(children: [
                    for (final c in rows.take(_shown)) ...[
                      _KategoriTile(
                        row: c,
                        dupCount: _nameCounts['${c['category_name']}'] ?? 1,
                        onTap: () => _openDetail(c),
                        onEdit: AccessStore.instance.can('kategori', 'initiate')
                            ? () => _openForm(row: c)
                            : null,
                      ),
                      const SizedBox(height: 8),
                    ],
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

class _KategoriTile extends StatelessWidget {
  final Map<String, dynamic> row;
  final int dupCount;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  const _KategoriTile({
    required this.row,
    required this.dupCount,
    required this.onTap,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final name = '${row['category_name'] ?? '-'}';
    final isIncome = toNum(row['category_type']) == 1;
    final color = AppColors.chipFor(name);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      onTap: onTap,
      child: Row(children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: color.withValues(alpha: isDarkMode(context) ? 0.22 : 0.13),
            borderRadius: BorderRadius.circular(13),
          ),
          child: Icon(
            categoryIcon(name, income: isIncome),
            size: 19,
            color: color,
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              if (dupCount > 1) ...[
                const SizedBox(width: 6),
                ToneBadge('$dupCount×', tone: 'warn'),
              ],
            ]),
            const SizedBox(height: 2),
            Text(
              '${isIncome ? 'Pemasukan' : 'Pengeluaran'} · efektif ${fmtDateTime(effectiveDate(row))}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ]),
        ),
        IconButton(
          onPressed: onEdit,
          tooltip: 'Ubah kategori',
          icon: const Icon(Icons.edit_outlined, size: 18),
          visualDensity: VisualDensity.compact,
        ),
      ]),
    );
  }
}

class _CountCard extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  const _CountCard(
      {required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    final foreground = readableTextColor(context, color,
        background: Color.alphaBlend(
            color.withValues(alpha: isDarkMode(context) ? .14 : .09),
            Theme.of(context).colorScheme.surface));
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDarkMode(context) ? 0.14 : 0.09),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Row(children: [
        Icon(Icons.circle, size: 8, color: color),
        const SizedBox(width: 7),
        Expanded(
          child: Text(label,
              style: TextStyle(
                  fontSize: 12,
                  color: foreground,
                  fontWeight: FontWeight.w500)),
        ),
        Text(
          '$value',
          style: TextStyle(
            fontFamily: AppTypography.family,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: foreground,
          ),
        ),
      ]),
    );
  }
}

class _TypeSelector extends StatefulWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const _TypeSelector({required this.value, required this.onChanged});

  @override
  State<_TypeSelector> createState() => _TypeSelectorState();
}

class _TypeSelectorState extends State<_TypeSelector> {
  late int _value = widget.value;

  @override
  Widget build(BuildContext context) {
    Widget btn(String label, int v, Color color) {
      final selected = _value == v;
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: () {
            setState(() => _value = v);
            widget.onChanged(v);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: selected ? color : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                  color: selected ? color : Theme.of(context).dividerColor),
            ),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? Colors.white
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Row(children: [
      btn('Pemasukan', 1, AppColors.income),
      const SizedBox(width: 8),
      btn('Pengeluaran', 2, AppColors.expense),
    ]);
  }
}
