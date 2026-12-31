/// Transactions with calendar filters, time ordering and direction-aware categories.
library;

import 'package:flutter/material.dart';

import 'package:flutter/services.dart' show HapticFeedback;

import '../service/diagnostics.dart';

import '../config.dart';
import '../service/access_store.dart';
import '../service/api.dart';
import '../service/payload.dart' as payload;
import '../store/app_store.dart';
import '../theme.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart';
import '../util/list_page.dart';
import '../util/transaction_filters.dart';
import '../widgets/transaction_period_picker.dart';
import '../widgets/category_selector.dart';
import '../widgets/account_picker.dart';
import '../widgets/app_sheet.dart';
import '../widgets/common.dart';
import '../widgets/form_fields.dart';
import '../widgets/paged_rows.dart';
import '../widgets/quick_entry_sheet.dart';
import '../widgets/transfer_sheet.dart';

class TransaksiScreen extends StatefulWidget {
  const TransaksiScreen({super.key});

  @override
  State<TransaksiScreen> createState() => _TransaksiScreenState();
}

class _TransaksiScreenState extends State<TransaksiScreen> {
  GateState _gate = const GateState(status: GateStatus.loading);
  late final _list = PagedList(_fetch)..addListener(_changed);
  bool _opening = false;
  String _search = '';
  String _filterJenis = '';
  TransactionPeriod _period = TransactionPeriod.all;
  DateTime _anchor = DateTime.now();
  DateTime? _rangeEnd;
  bool _newestFirst = true;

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

  bool get _filtered =>
      _search.trim().isNotEmpty ||
      _filterJenis.isNotEmpty ||
      _period != TransactionPeriod.all;

  Future<ListPage> _fetch(int page) {
    final bounds = _period == TransactionPeriod.all
        ? null
        : periodBounds(_period, _anchor, rangeEnd: _rangeEnd);
    return api.pageTransaksi('${_gate.account?['id']}',
        search: _search,
        jenis: _filterJenis,
        start: bounds?.start,
        end: bounds?.end,
        newestFirst: _newestFirst,
        page: page);
  }

  Future<void> _evaluate() async {
    setState(() => _gate = const GateState(status: GateStatus.loading));
    final gate = await AppStore.instance.evaluateGate();
    if (!mounted) return;
    setState(() => _gate = gate);
    if (gate.status == GateStatus.ready && gate.account != null) {
      await _list.reload();
      AppStore.instance.prefetchKategori('${gate.account!['id']}');
    }
  }

  /// Respons tanpa nama kategori dilengkapi dari daftar kategori kantong.
  Map<String, dynamic> _withCategory(Map<String, dynamic> row) {
    final raw = row['category'];
    if (raw is! Map || raw['category_name'] != null) return row;
    final known =
        AppStore.instance.cachedKategori('${_gate.account?['id']}') ?? [];
    for (final category in known) {
      if (toNum(category['id']) == toNum(raw['id'])) {
        return {...row, 'category': category};
      }
    }
    return row;
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    final messenger = ScaffoldMessenger.of(context);
    final deleted = await confirmDelete(context,
        title: row['transfer'] is Map ? 'Hapus transfer?' : 'Hapus transaksi?',
        message: row['transfer'] is Map
            ? 'Transfer senilai ${fmtMoney(row['nominal'])} akan dihapus dari '
                'kedua kantong dan saldonya disesuaikan. Biaya transfer '
                'dihapus terpisah.'
            : 'Transaksi “${row['name'] ?? '-'}” senilai '
                '${fmtMoney(row['nominal'])} akan dihapus dan saldo kantong '
                'disesuaikan.',
        inUse: 'Transaksi ini sedang dipakai data lain.',
        delete: () => api.deleteTransaksi('${row['id']}'));
    if (!deleted) return;
    AppStore.instance.invalidateData('${_gate.account?['id']}');
    if (row['transfer'] case {'account': {'id': final Object other}}) {
      AppStore.instance.invalidateData('$other');
    }
    messenger.showSnackBar(SnackBar(
        content: Text(row['transfer'] is Map
            ? 'Transfer dihapus dari kedua kantong.'
            : 'Transaksi dihapus.')));
    if (mounted) await _list.reload();
  }

  Future<void> _openForm({Map<String, dynamic>? row}) async {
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
        (context) => TransactionEditorSheet(
            row: row,
            akunId: account['id'],
            kategori: categories,
            defaultJenis:
                _filterJenis.isEmpty ? 2 : int.tryParse(_filterJenis) ?? 2,
            onSaved: () {
              // Tulis berhasil -> buang cache kantong ini agar layar lain ikut segar.
              AppStore.instance.invalidateData('${account['id']}');
              return _list.reload();
            }));
  }

  Future<void> _other(Future<bool> Function() record) async {
    if (await record() && mounted) await _evaluate();
  }

  Future<void> _openDetail(Map<String, dynamic> row) async {
    Map<String, dynamic> fresh = row;
    try {
      fresh = await api.getTransaksi('${_gate.account?['id']}', '${row['id']}');
    } catch (_) {}
    if (!mounted) return;
    final canEdit = AccessStore.instance.can('transaksi', 'initiate');
    final income = toNum(fresh['jenis']) == 1;
    final note = visibleTransactionNote(fresh['description']);
    final transfer = fresh['transfer'];
    final other = transfer is Map ? transfer['account'] : null;
    await showDetailSheet(context,
        title: 'Detail transaksi',
        name: '${fresh['name'] ?? '-'}',
        amount: '${income ? '+' : '−'}${fmtMoney(fresh['nominal'])}',
        amountColor: income && transfer is! Map
            ? toneColor(context, 'income')
            : null,
        pairs: [
          if (transfer is Map) ...[
            ('Jenis', 'Transfer antar kantong'),
            if (other is Map)
              (income ? 'Dari kantong' : 'Ke kantong', other['name'])
          ] else ...[
            ('Jenis', Cfg.directionLabel(fresh['jenis'])),
            (
              'Kategori',
              fresh['category'] is Map
                  ? '${fresh['category']['category_name']}'
                  : 'Belum ada'
            ),
          ],
          ('Tanggal', fmtDateTime(fresh['transactionDate'])),
          if (note.isNotEmpty) ('Catatan', note)
        ],
        raw: fresh,
        destructive: canEdit ? ('Hapus', () => _delete(fresh)) : null,
        // Satu sisi transfer tidak bisa diubah sendiri.
        primary: canEdit && transfer is! Map
            ? ('Ubah', () => _openForm(row: fresh))
            : null);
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
          subtitle: _gate.stale
              ? 'Kantong yang dipilih sudah tidak ada. Silakan pilih ulang.'
              : 'Pilih satu kantong untuk melihat transaksinya (${_gate.listLength} terdaftar).');
    }

    final income = toNum(_list.summary['income']) ?? 0;
    final expense = toNum(_list.summary['expense']) ?? 0;
    final shown = _list.rows;
    final account = _gate.account;

    return RefreshIndicator(
        onRefresh: () async {
          AppStore.instance.refresh();
          await _evaluate();
        },
        child: ListView(padding: kScreenPadding, children: [
          PageHeader(
              title: 'Transaksi',
              subtitle: account == null ? null : '${account['name'] ?? ''} ',
              actions: [
                if (canTransfer || canQuickEntry)
                  PopupMenuButton<Future<bool> Function()>(
                      tooltip: 'Cara mencatat lain',
                      icon: const Icon(Icons.more_vert_rounded),
                      onSelected: _other,
                      itemBuilder: (_) => [
                            if (canQuickEntry)
                              PopupMenuItem(
                                  value: () =>
                                      showQuickEntrySheet(context, account!),
                                  child: const Text('Catat dengan AI')),
                            if (canTransfer)
                              PopupMenuItem(
                                  value: () => showTransferSheet(context),
                                  child: const Text('Transfer antar kantong')),
                          ]),
                FilledButton.icon(
                    onPressed: AccessStore.instance.can('transaksi', 'initiate')
                        ? () => _openForm()
                        : null,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Catat'))
              ]),
          ListSearchField(
              label: 'Cari transaksi',
              hint: 'Nama, kategori, nominal, atau catatan',
              onChanged: (v) {
                setState(() => _search = v);
                _list.searchChanged(v);
              }),
          const SizedBox(height: AppSpace.xs),
          TransactionPeriodPicker(
              period: _period,
              anchor: _anchor,
              rangeEnd: _rangeEnd,
              newestFirst: _newestFirst,
              onChanged: (period, anchor, end) {
                setState(() {
                  _period = period;
                  _anchor = anchor;
                  _rangeEnd = end;
                });
                _list.reload();
              },
              onSort: (value) {
                setState(() => _newestFirst = value);
                _list.reload();
              }),
          FilterChips(
              options: const {
                '': 'Semua',
                '1': 'Pemasukan',
                '2': 'Pengeluaran'
              },
              selected: _filterJenis,
              onSelected: (v) {
                setState(() => _filterJenis = v);
                _list.reload();
              }),
          const SizedBox(height: AppSpace.md),
          if (shown.isNotEmpty && _list.error == null) ...[
            CashFlowCard(
                caption: 'Ringkasan ${_list.total} transaksi sesuai filter',
                income: income,
                expense: expense,
                showNet: true),
            const SizedBox(height: AppSpace.lg)
          ],
          PagedRows(
              list: _list,
              loadingText: 'Memuat transaksi…',
              noun: 'transaksi',
              empty: _filtered
                  ? const EmptyState(
                      icon: Icons.search_off_rounded,
                      text: 'Tidak ada transaksi yang cocok',
                      hint: 'Ubah periode, kata kunci, atau jenisnya.')
                  : EmptyState(
                      text: 'Belum ada transaksi di kantong ini',
                      hint: AccessStore.instance.can('transaksi', 'initiate')
                          ? 'Tekan Catat untuk menambahkan yang pertama.'
                          : null),
              sectionOf: (i) => fmtDate(shown[i]['transactionDate']),
              builder: (i) => TransactionTile(
                  row: _withCategory(shown[i]),
                  showDate: false,
                  onTap: () => _openDetail(shown[i])))
        ]));
  }
}

class TransactionEditorSheet extends StatefulWidget {
  final Map<String, dynamic>? row;
  final List<Map<String, dynamic>> kategori;
  final int defaultJenis;

  /// ID kantong aktif ikut dikirim pada create/update; lihat payload.dart.
  final Object? akunId;
  final Future<void> Function() onSaved;
  const TransactionEditorSheet(
      {super.key,
      required this.kategori,
      required this.defaultJenis,
      required this.onSaved,
      this.akunId,
      this.row});

  @override
  State<TransactionEditorSheet> createState() => _TransaksiSheetState();
}

class _TransaksiSheetState extends State<TransactionEditorSheet> {
  late final TextEditingController _name;
  late final TextEditingController _description;
  late final TextEditingController _nominal;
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
    _description =
        TextEditingController(text: visibleTransactionNote(r?['description']));
    _nominal = TextEditingController(
        text: amountText(toNum(r?['nominal'])));
    _jenis = toNum(r?['jenis'])?.toInt() ?? widget.defaultJenis;
    _categoryId = r?['category'] is Map ? toNum(r!['category']['id']) : null;
    _date = parseDate(r?['transactionDate']) ?? DateTime.now();
  }

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _nominal.dispose();
    super.dispose();
  }

  void _changeDirection(int value) {
    setState(() {
      _jenis = value;
      if (!categoryMatchesDirection(widget.kategori, _categoryId, value))
        _categoryId = null;
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(_date));
    if (picked != null) {
      setState(() => _date = DateTime(
          _date.year, _date.month, _date.day, picked.hour, picked.minute));
    }
  }

  Future<void> _save() async {
    final nominal = parseAmount(_nominal.text);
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
            description: updatedTransactionNote(
                widget.row!['description'], _description.text),
            jenis: _jenis,
            nominal: nominal,
            transactionDate: _date,
            akunId: widget.akunId,
            categoryId: _categoryId));
      } else {
        await api.createTransaksi(payload.transaksiCreate(
            name: _name.text,
            description: _description.text,
            jenis: _jenis,
            nominal: nominal,
            transactionDate: _date,
            akunId: widget.akunId,
            categoryId: _categoryId));
      }
      await widget.onSaved();
      if (!mounted) return;
      HapticFeedback.lightImpact();
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content:
              Text(_isEdit ? 'Transaksi diperbarui.' : 'Transaksi dicatat.')));
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _busy = false;
      });
    }
  }

  void _add(int increment) {
    HapticFeedback.selectionClick();
    _nominal.text = amountText((parseAmount(_nominal.text) ?? 0) + increment);
  }

  @override
  Widget build(BuildContext context) {
    String two(int value) => value.toString().padLeft(2, '0');
    return AppSheet(
        title: _isEdit ? 'Ubah transaksi' : 'Catat transaksi',
        closeTooltip: 'Tutup formulir transaksi',
        footer: SubmitFooter(
            label: _isEdit ? 'Simpan perubahan' : 'Simpan',
            busy: _busy,
            error: _error,
            onPressed: _save),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CashDirectionSelector(value: _jenis, onChanged: _changeDirection),
          const SizedBox(height: AppSpace.xl),
          AmountField(controller: _nominal, label: 'Nominal transaksi'),
          const SizedBox(height: AppSpace.sm),
          Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.xs, children: [
            for (final increment in const [10000, 50000, 100000])
              ActionChip(
                  label: Text('+${increment ~/ 1000}rb'),
                  onPressed: () => _add(increment))
          ]),
          const SizedBox(height: AppSpace.lg),
          CategorySelector(
              categories: widget.kategori,
              direction: _jenis,
              selectedId: _categoryId,
              onChanged: (id) => setState(() => _categoryId = id)),
          const SizedBox(height: AppSpace.lg),
          TextField(
              controller: _name,
              decoration: const InputDecoration(
                  labelText: 'Nama transaksi *', hintText: 'Belanja mingguan'),
              textCapitalization: TextCapitalization.sentences),
          const SizedBox(height: AppSpace.md),
          AdaptiveTiles(minWidth: 150, children: [
            DateField(
                initial: _date,
                onChanged: (v) => _date = DateTime(
                    v.year, v.month, v.day, _date.hour, _date.minute)),
            PickerField(
                label: 'Jam',
                icon: Icons.schedule_rounded,
                value: '${two(_date.hour)}:${two(_date.minute)}',
                onTap: _pickTime)
          ]),
          const SizedBox(height: AppSpace.md),
          TextField(
              controller: _description,
              decoration:
                  const InputDecoration(labelText: 'Catatan (opsional)'),
              maxLines: 2),
          if (_isEdit) ...[
            const SizedBox(height: AppSpace.md),
            Text(kNotes['transaksiImmutables']!,
                style: Theme.of(context).textTheme.bodySmall)
          ]
        ]));
  }
}
