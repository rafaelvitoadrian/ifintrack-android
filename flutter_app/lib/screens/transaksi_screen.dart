/// Transactions with calendar filters, time ordering and direction-aware categories.
library;

import 'package:flutter/material.dart';
import '../service/diagnostics.dart';

import '../config.dart';
import '../service/access_store.dart';
import '../service/api.dart';
import '../service/payload.dart' as payload;
import '../store/app_store.dart';
import '../theme.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart';
import '../util/transaction_filters.dart';
import '../widgets/transaction_period_picker.dart';
import '../widgets/category_selector.dart';
import '../widgets/account_picker.dart';
import '../widgets/common.dart';

class TransaksiScreen extends StatefulWidget {
  const TransaksiScreen({super.key});

  @override
  State<TransaksiScreen> createState() => _TransaksiScreenState();
}

class _TransaksiScreenState extends State<TransaksiScreen> {
  static const int pageSize = 25;

  GateState _gate = const GateState(status: GateStatus.loading);
  List<Map<String, dynamic>>? _list;
  List<Map<String, dynamic>> _kategori = [];
  bool _loading = false;
  Object? _error;
  String _search = '';
  String _filterJenis = '';
  TransactionPeriod _period = TransactionPeriod.all;
  DateTime _anchor = DateTime.now();
  DateTime? _rangeEnd;
  bool _newestFirst = true;
  int _limit = pageSize;
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _evaluate();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
    final id = '${account['id']}';
    final cachedT = AppStore.instance.cachedTransaksi(id);
    final cachedC = AppStore.instance.cachedKategori(id);
    if (cachedT != null && cachedC != null) {
      setState(() {
        _list = cachedT;
        _kategori = cachedC;
        _loading = false;
        _error = null;
        _limit = pageSize;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        AppStore.instance.loadTransaksi(id),
        AppStore.instance
            .loadKategori(id)
            .catchError((_) => <Map<String, dynamic>>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _list = results[0];
        _kategori = results[1];
        _loading = false;
        _limit = pageSize;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  ({num income, num expense, num net}) _totals(
      List<Map<String, dynamic>> rows) {
    num income = 0, expense = 0;
    for (final t in rows) {
      final n = toNum(t['nominal']) ?? 0;
      final j = toNum(t['jenis']);
      if (j == 1) {
        income += n;
      } else if (j == 2) {
        expense += n;
      }
    }
    return (income: income, expense: expense, net: income - expense);
  }

  /// Respons tanpa kategori dilengkapi dari daftar kategori kantong berdasarkan ID.
  List<Map<String, dynamic>> get _visible {
    final q = _search.trim().toLowerCase();
    final byId = <num, Map<String, dynamic>>{
      for (final c in _kategori)
        if (toNum(c['id']) != null) toNum(c['id'])!: c,
    };
    final rows = <Map<String, dynamic>>[];
    for (final t in _list ?? []) {
      if (!matchesPeriod(t, _period, _anchor, rangeEnd: _rangeEnd)) continue;
      if (_filterJenis.isNotEmpty &&
          '${toNum(t['jenis'])?.toInt()}' != _filterJenis) continue;

      Map<String, dynamic>? cat;
      final raw = t['category'];
      if (raw is Map && raw['category_name'] != null) {
        cat = Map<String, dynamic>.from(raw);
      } else {
        final id = toNum(raw is Map ? raw['id'] : null);
        if (id != null) cat = byId[id];
      }
      final row = cat == null ? t : <String, dynamic>{...t, 'category': cat};

      if (q.isNotEmpty) {
        final haystack = [
          '${row['name'] ?? ''}',
          '${row['description'] ?? ''}',
          '${row['internalreference'] ?? ''}',
          '${row['externalreference'] ?? ''}',
          '${row['nominal'] ?? ''}',
          '${cat?['category_name'] ?? ''}',
        ].join(' ').toLowerCase();
        if (!haystack.contains(q)) continue;
      }
      rows.add(row);
    }
    rows.sort(
        (a, b) => compareTransactionDates(a, b, newestFirst: _newestFirst));
    return rows;
  }

  Future<void> _openForm({Map<String, dynamic>? row}) async {
    final account = _gate.account;
    if (account == null) return;
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => TransactionEditorSheet(
        row: row,
        akunId: account['id'],
        kategori: _kategori,
        defaultJenis:
            _filterJenis.isEmpty ? 2 : int.tryParse(_filterJenis) ?? 2,
        onSaved: () {
          // Tulis berhasil -> buang cache kantong ini agar layar lain ikut segar.
          AppStore.instance.invalidateData('${account['id']}');
          return _load(account);
        },
      ),
    );
    if (created == true) _load(account);
  }

  Future<void> _openDetail(Map<String, dynamic> row) async {
    Map<String, dynamic> fresh = row;
    try {
      fresh = await api.getTransaksi('${_gate.account?['id']}', '${row['id']}');
    } catch (_) {}
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Detail transaksi'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            KvList(pairs: [
              ('Nama', '${fresh['name']}'),
              ('Deskripsi', '${fresh['description'] ?? 'Belum ada'}'),
              ('Jenis', Cfg.directionLabel(fresh['jenis'])),
              ('Nominal', fmtMoney(fresh['nominal'])),
              ('Tanggal', fmtDateTime(fresh['transactionDate'])),
              (
                'Kategori',
                fresh['category'] is Map
                    ? '${fresh['category']['category_name']}'
                    : 'Belum ada'
              ),
              ('Internal ref', '${fresh['internalreference'] ?? 'Belum ada'}'),
              ('External ref', '${fresh['externalreference'] ?? 'Belum ada'}'),
            ]),
            const SizedBox(height: 10),
            RawJsonSection(value: fresh),
          ]),
        ),
        actions: [
          if (AccessStore.instance.can('transaksi', 'initiate'))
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
        subtitle: _gate.stale
            ? 'Kantong yang dipilih sudah tidak ada. Silakan pilih ulang.'
            : 'Pilih satu kantong untuk melihat transaksinya (${_gate.listLength} terdaftar).',
      );
    }

    final visible = _visible;
    final totals = _totals(visible);
    final shown = visible.take(_limit).toList();
    final account = _gate.account;

    return RefreshIndicator(
      onRefresh: () async {
        AppStore.instance.refresh();
        await _evaluate();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          PageHeader(
            title: 'Transaksi',
            subtitle: account == null
                ? null
                : '${account['name'] ?? ''} · ${account['accountNumber'] ?? ''}',
            actions: [
              FilledButton.icon(
                onPressed: AccessStore.instance.can('transaksi', 'initiate')
                    ? () => _openForm()
                    : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Catat'),
              ),
            ],
          ),
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              labelText: 'Cari transaksi',
              hintText: 'Nama, nominal, atau catatan',
              prefixIcon: const Icon(Icons.search_rounded, size: 19),
              suffixIcon: _search.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Hapus pencarian',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {
                          _search = '';
                          _limit = pageSize;
                        });
                      }),
            ),
            onChanged: (value) => setState(() {
              _search = value;
              _limit = pageSize;
            }),
          ),
          const SizedBox(height: 14),
          TransactionPeriodPicker(
            period: _period,
            anchor: _anchor,
            rangeEnd: _rangeEnd,
            newestFirst: _newestFirst,
            onChanged: (period, anchor, end) => setState(() {
              _period = period;
              _anchor = anchor;
              _rangeEnd = end;
              _limit = pageSize;
            }),
            onSort: (value) => setState(() {
              _newestFirst = value;
              _limit = pageSize;
            }),
          ),
          const SizedBox(height: 8),
          if (_list != null) ...[
            Text('Ringkasan ${visible.length} transaksi sesuai filter',
                style: Theme.of(context).textTheme.labelSmall),
            const SizedBox(height: 8),
            AppCard(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  Row(children: [
                    const Expanded(
                        child: Text('Arus kas periode ini',
                            style: TextStyle(fontWeight: FontWeight.w700))),
                    if (!_loading && _list != null)
                      ToneBadge(totals.net >= 0 ? 'Surplus' : 'Defisit',
                          tone: totals.net >= 0 ? 'income' : 'expense'),
                  ]),
                  const SizedBox(height: 16),
                  AdaptiveTiles(minWidth: 125, children: [
                    _SummaryPill(
                      label: 'Pemasukan',
                      value: fmtMoney(totals.income, wrap: true),
                      color: AppColors.income,
                      icon: Icons.south_west_rounded,
                    ),
                    _SummaryPill(
                      label: 'Pengeluaran',
                      value: fmtMoney(totals.expense, wrap: true),
                      color: AppColors.expense,
                      icon: Icons.north_east_rounded,
                    ),
                  ]),
                  const SizedBox(height: 14),
                  const Divider(),
                  const SizedBox(height: 12),
                  Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        const Text('Selisih bersih'),
                        Text(fmtMoney(totals.net, wrap: true),
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                      ]),
                ])),
            const SizedBox(height: 14),
          ],
          const SizedBox(height: 10),
          FilterChips(
            options: const ['', '1', '2'],
            selected: _filterJenis,
            labels: const {'': 'Semua', '1': 'Pemasukan', '2': 'Pengeluaran'},
            onSelected: (v) => setState(() {
              _filterJenis = v;
              _limit = pageSize;
            }),
          ),
          const SizedBox(height: 12),
          WithLoading(
            loading: _loading,
            error: _error,
            onRetry: () => account != null ? _load(account) : _evaluate(),
            text: 'Memuat transaksi…',
            child: shown.isEmpty
                ? AppCard(
                    child: EmptyState(
                      icon: Icons.receipt_long_outlined,
                      text: (_list ?? []).isNotEmpty
                          ? 'Tidak ada transaksi yang cocok'
                          : 'Belum ada transaksi di kantong ini',
                      hint: (_list ?? []).isNotEmpty
                          ? 'Ubah periode, kata kunci, atau filter jenis.'
                          : 'Tekan "Catat" untuk menambah transaksi pertama.',
                    ),
                  )
                : Column(children: [
                    for (var index = 0; index < shown.length; index++) ...[
                      if (index == 0 ||
                          '${shown[index]['transactionDate'] ?? ''}'
                                  .split('T')
                                  .first !=
                              '${shown[index - 1]['transactionDate'] ?? ''}'
                                  .split('T')
                                  .first)
                        Padding(
                            padding: const EdgeInsets.fromLTRB(2, 12, 2, 10),
                            child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                    fmtDate(shown[index]['transactionDate']),
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium))),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
                          onTap: () => _openDetail(shown[index]),
                          child: TransactionTile(row: shown[index]),
                        ),
                      ),
                    ],
                    if (visible.length > shown.length)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Column(children: [
                          OutlinedButton.icon(
                            onPressed: () => setState(() => _limit =
                                (visible.length < _limit + pageSize
                                    ? visible.length
                                    : _limit + pageSize)),
                            icon:
                                const Icon(Icons.expand_more_rounded, size: 18),
                            label: Text(
                              'Muat ${pageSize < visible.length - shown.length ? pageSize : visible.length - shown.length} lagi',
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${shown.length} dari ${visible.length} transaksi',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ]),
                      ),
                  ]),
          ),
        ],
      ),
    );
  }
}

class _SummaryPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;
  const _SummaryPill({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final dark = isDarkMode(context);
    final foreground = readableTextColor(context, color,
        background: Color.alphaBlend(color.withValues(alpha: dark ? .14 : .09),
            Theme.of(context).colorScheme.surface));
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.14 : 0.09),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Expanded(
              child: Text(label,
                  maxLines: 2,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: foreground))),
        ]),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontFamily: AppTypography.family,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: foreground,
          ),
        ),
      ]),
    );
  }
}

class TransactionEditorSheet extends StatefulWidget {
  final Map<String, dynamic>? row;
  final List<Map<String, dynamic>> kategori;
  final int defaultJenis;

  /// ID kantong aktif ikut dikirim pada create/update; lihat payload.dart.
  final Object? akunId;
  final Future<void> Function() onSaved;
  const TransactionEditorSheet({
    super.key,
    required this.kategori,
    required this.defaultJenis,
    required this.onSaved,
    this.akunId,
    this.row,
  });

  @override
  State<TransactionEditorSheet> createState() => _TransaksiSheetState();
}

class _TransaksiSheetState extends State<TransactionEditorSheet> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _nominal;
  late final TextEditingController _external;
  late int _jenis;
  Object? _categoryId;
  late DateTime _date;
  bool _busy = false;
  String? _error;

  bool get _isEdit => widget.row != null;

  @override
  void initState() {
    super.initState();
    final r = widget.row;
    _name = TextEditingController(text: '${r?['name'] ?? ''}');
    _description = TextEditingController(text: '${r?['description'] ?? ''}');
    _nominal = TextEditingController(
      text: r == null ? '' : '${toNum(r['nominal'])?.toInt() ?? ''}',
    );
    _external = TextEditingController(text: '${r?['externalreference'] ?? ''}');
    _jenis = toNum(r?['jenis'])?.toInt() ?? widget.defaultJenis;
    _categoryId = r?['category'] is Map ? toNum(r!['category']['id']) : null;
    _date = parseDate(r?['transactionDate']) ?? DateTime.now();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _nominal.dispose();
    _external.dispose();
    super.dispose();
  }

  void _changeDirection(int value) {
    setState(() {
      _jenis = value;
      if (!categoryMatchesDirection(widget.kategori, _categoryId, value))
        _categoryId = null;
    });
  }

  Future<void> _pickDate({bool time = false}) async {
    if (time) {
      final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(_date),
      );
      if (picked != null) {
        setState(() => _date = DateTime(
            _date.year, _date.month, _date.day, picked.hour, picked.minute));
      }
    } else {
      final picked = await showDatePicker(
        context: context,
        initialDate: _date,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
      );
      if (picked != null) {
        setState(() => _date = DateTime(
            picked.year, picked.month, picked.day, _date.hour, _date.minute));
      }
    }
  }

  Future<void> _save() async {
    final nominal =
        toNum(_nominal.text.replaceAll('.', '').replaceAll(',', '.'));
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Nama transaksi wajib diisi.');
      return;
    }
    if (nominal == null || nominal <= 0) {
      setState(() => _error = 'Nominal harus lebih dari 0.');
      return;
    }
    if (!categoryMatchesDirection(widget.kategori, _categoryId, _jenis)) {
      setState(() =>
          _error = 'Pilih ulang kategori yang sesuai dengan jenis transaksi.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_isEdit) {
        await api.updateTransaksi(payload.transaksiUpdate(
          id: widget.row!['id'],
          name: _name.text,
          description: _description.text,
          jenis: _jenis,
          nominal: nominal,
          transactionDate: _date,
          akunId: widget.akunId,
          categoryId: _categoryId,
        ));
      } else {
        await api.createTransaksi(payload.transaksiCreate(
          name: _name.text,
          description: _description.text,
          jenis: _jenis,
          nominal: nominal,
          transactionDate: _date,
          akunId: widget.akunId,
          categoryId: _categoryId,
          externalreference: _external.text,
        ));
      }
      await widget.onSaved();
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_isEdit ? 'Transaksi diperbarui.' : 'Transaksi dicatat.'),
      ));
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = isDarkMode(context);
    final isIncome = _jenis == 1;
    final accent = isIncome ? AppColors.income : AppColors.expense;
    final amountColor = toneColor(context, isIncome ? 'income' : 'expense');

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
        decoration: BoxDecoration(
          color: dark ? AppColors.cardDark : Colors.white,
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 2),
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
            padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
            child: Row(children: [
              Expanded(
                child: Text(
                  _isEdit ? 'Ubah Transaksi' : 'Catat Transaksi',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Tutup formulir transaksi',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ]),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest
                            .withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                      child: AdaptiveTiles(minWidth: 120, children: [
                        SizedBox(
                          child: _SegmentButton(
                            label: 'Pemasukan',
                            selected: isIncome,
                            color: AppColors.income,
                            onTap: () => _changeDirection(1),
                          ),
                        ),
                        SizedBox(
                          child: _SegmentButton(
                            label: 'Pengeluaran',
                            selected: !isIncome,
                            color: AppColors.expense,
                            onTap: () => _changeDirection(2),
                          ),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: dark ? 0.14 : 0.08),
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        border:
                            Border.all(color: accent.withValues(alpha: 0.25)),
                      ),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Text(
                                'Rp',
                                style: TextStyle(
                                  fontFamily: AppTypography.family,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  color: amountColor,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: TextField(
                                  controller: _nominal,
                                  keyboardType: TextInputType.number,
                                  style: TextStyle(
                                    fontFamily: AppTypography.family,
                                    fontSize: 24,
                                    fontWeight: FontWeight.w700,
                                    color: amountColor,
                                    letterSpacing: -0.5,
                                  ),
                                  decoration: const InputDecoration(
                                    hintText: '0',
                                    labelText: 'Nominal transaksi',
                                    floatingLabelBehavior:
                                        FloatingLabelBehavior.always,
                                    semanticCounterText:
                                        'Nominal transaksi dalam rupiah',
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    filled: false,
                                    isDense: true,
                                    contentPadding: EdgeInsets.zero,
                                  ),
                                ),
                              ),
                            ]),
                            const SizedBox(height: 12),
                            Wrap(spacing: 8, runSpacing: 4, children: [
                              for (final increment in [10000, 50000, 100000])
                                ActionChip(
                                    label: Text('+${increment ~/ 1000}rb'),
                                    onPressed: () {
                                      final current = toNum(_nominal.text
                                              .replaceAll('.', '')
                                              .replaceAll(',', '.')) ??
                                          0;
                                      _nominal.text = '${current + increment}'
                                          .replaceAll('.', ',');
                                    }),
                            ]),
                          ]),
                    ),
                    const SizedBox(height: 16),
                    CategorySelector(
                      categories: widget.kategori,
                      direction: _jenis,
                      selectedId: _categoryId,
                      onChanged: (id) => setState(() => _categoryId = id),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _name,
                      decoration: const InputDecoration(
                        labelText: 'Nama transaksi *',
                        hintText: 'Keterangan transaksi',
                        prefixIcon: Icon(Icons.edit_note_rounded, size: 19),
                      ),
                      textCapitalization: TextCapitalization.sentences,
                    ),
                    const SizedBox(height: 10),
                    AdaptiveTiles(minWidth: 150, children: [
                      SizedBox(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          onTap: () => _pickDate(),
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Tanggal',
                              prefixIcon:
                                  Icon(Icons.calendar_today_rounded, size: 18),
                            ),
                            child: Text(
                              '${_date.day.toString().padLeft(2, '0')}/'
                              '${_date.month.toString().padLeft(2, '0')}/${_date.year}',
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          onTap: () => _pickDate(time: true),
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Jam',
                              prefixIcon:
                                  Icon(Icons.schedule_rounded, size: 18),
                            ),
                            child: Text(
                              '${_date.hour.toString().padLeft(2, '0')}:'
                              '${_date.minute.toString().padLeft(2, '0')}',
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _description,
                      decoration: const InputDecoration(
                        labelText: 'Catatan (opsional)',
                        prefixIcon: Icon(Icons.notes_rounded, size: 19),
                      ),
                      maxLines: 2,
                    ),
                    if (!_isEdit) ...[
                      const SizedBox(height: 10),
                      if (diagnosticsAllowed)
                        TextField(
                          controller: _external,
                          decoration: const InputDecoration(
                            labelText: 'External reference (opsional)',
                            prefixIcon: Icon(Icons.tag_rounded, size: 19),
                          ),
                        ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Callout(tone: 'error', text: safeErrorText(_error)),
                    ],
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: _busy ? null : _save,
                      style: FilledButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: Colors.white),
                      child: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2.2, color: Colors.white),
                            )
                          : Text(_isEdit ? 'Simpan perubahan' : 'Simpan'),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      kNotes['transaksiImmutables']!,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  const _SegmentButton({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.family,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: selected
                  ? Colors.white
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
