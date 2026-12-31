import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import '../service/access_store.dart';
import '../service/ai_chat_service.dart';
import '../service/api.dart';
import '../service/payload.dart' as payload;
import '../service/session_store.dart';
import '../store/app_store.dart';
import '../theme.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart';
import '../util/transaction_filters.dart';
import 'app_sheet.dart';
import 'brand.dart' show MenuIcon;
import 'category_selector.dart';
import 'common.dart';
import 'form_fields.dart';

bool get canQuickEntry =>
    AccessStore.instance.can('ai', 'initiate') &&
    AccessStore.instance.can('transaksi', 'initiate');

/// Tulis bebas, periksa hasil bacaan AI, lalu simpan. Mengembalikan true bila
/// ada transaksi yang tersimpan, juga bila hanya sebagian.
Future<bool> showQuickEntrySheet(
    BuildContext context, Map<String, dynamic> account,
    {AiChatService? service}) async {
  final categories = await AppStore.instance
      .loadKategori('${account['id']}')
      .catchError((_) => <Map<String, dynamic>>[]);
  if (!context.mounted) return false;
  final before = AppStore.instance.dataRevision;
  await showAppSheet<void>(
      context,
      (_) => QuickEntrySheet(
          account: account,
          categories: categories,
          service: service ?? AiChatService()));
  return AppStore.instance.dataRevision != before;
}

class QuickEntrySheet extends StatefulWidget {
  final Map<String, dynamic> account;
  final List<Map<String, dynamic>> categories;
  final AiChatService service;
  const QuickEntrySheet(
      {super.key,
      required this.account,
      required this.categories,
      required this.service});
  @override
  State<QuickEntrySheet> createState() => _QuickEntrySheetState();
}

class _QuickEntrySheetState extends State<QuickEntrySheet> {
  static const _maxLength = 2000;
  final _text = TextEditingController();

  /// null selama catatan masih ditulis.
  List<QuickEntryItem>? _items;
  bool _busy = false, _saving = false;
  Object? _error;

  @override
  void dispose() {
    widget.service.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    final text = _text.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Tulis dulu transaksi yang ingin dicatat.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final items = await widget.service
          .quickEntry(toNum(widget.account['id'])!.toInt(), text);
      if (mounted) setState(() => _items = items);
    } on AiCancelled {
      /* lembar sudah ditutup */
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Tanpa jam yang disebutkan, transaksi hari ini memakai jam sekarang dan
  /// hari lain tengah hari.
  static DateTime _time(DateTime date) {
    final now = DateTime.now();
    return DateUtils.isSameDay(date, now)
        ? now
        : DateTime(date.year, date.month, date.day, 12);
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final id = widget.account['id'];
    final left = _items!;
    final total = left.length;
    setState(() {
      _busy = _saving = true;
      _error = null;
    });
    try {
      // Satu per satu: yang tersimpan langsung keluar dari daftar, jadi mencoba
      // lagi tidak mencatatnya dua kali.
      while (left.isNotEmpty) {
        final item = left.first;
        await api.createTransaksi(payload.transaksiCreate(
            name: item.name,
            description: '',
            jenis: item.direction,
            nominal: item.amount,
            transactionDate: _time(item.date),
            akunId: id,
            categoryId: item.categoryId));
        left.remove(item);
        AppStore.instance.invalidateData('$id');
        if (mounted) setState(() {});
      }
      HapticFeedback.lightImpact();
      messenger
          .showSnackBar(SnackBar(content: Text('$total transaksi dicatat.')));
      if (mounted) {
        setState(() => _busy = _saving = false);
        Navigator.pop(context);
      }
    } on Object catch (e) {
      if (!mounted) return;
      final saved = total - left.length;
      setState(() {
        _busy = _saving = false;
        _error = saved == 0
            ? e
            : '$saved transaksi tersimpan, ${left.length} belum. $e';
      });
    }
  }

  Future<void> _edit(QuickEntryItem item) async {
    final name = TextEditingController(text: item.name);
    final amount = TextEditingController(text: amountText(item.amount));
    var direction = item.direction;
    Object? category = item.categoryId;
    var date = item.date;
    final changed = await showFormSheet(context,
        title: 'Periksa transaksi',
        submitLabel: 'Pakai',
        children: [
          StatefulBuilder(
              builder: (context, update) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CashDirectionSelector(
                            value: direction,
                            onChanged: (v) => update(() {
                                  if (v != direction) category = null;
                                  direction = v;
                                })),
                        const SizedBox(height: AppSpace.lg),
                        AmountField(
                            controller: amount, label: 'Nominal transaksi'),
                        const SizedBox(height: AppSpace.md),
                        CategorySelector(
                            categories: widget.categories,
                            direction: direction,
                            selectedId: category,
                            onChanged: (v) => update(() => category = v)),
                      ])),
          TextFormField(
              controller: name,
              validator: requiredField('Isi nama transaksi.'),
              decoration: const InputDecoration(labelText: 'Nama transaksi *'),
              textCapitalization: TextCapitalization.sentences),
          DateField(initial: date, onChanged: (v) => date = v),
        ],
        onSubmit: () async => true);
    if (!changed || !mounted) return;
    setState(() => item
      ..name = name.text.trim()
      ..amount = parseAmount(amount.text)!
      ..direction = direction
      ..categoryId = toNum(category)?.toInt()
      ..date = date);
  }

  String _category(QuickEntryItem item) {
    for (final row
        in categoriesForDirection(widget.categories, item.direction)) {
      if (toNum(row['id']) == item.categoryId) {
        return '${row['category_name']}';
      }
    }
    return 'Tanpa kategori';
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return PopScope(
        canPop: !_saving,
        child: AppSheet(
            title: 'Catat dengan AI',
            subtitle: 'Kantong ${widget.account['name'] ?? ''}',
            closable: !_saving,
            footer: SubmitFooter(
                label: items == null
                    ? 'Baca catatan'
                    : items.isEmpty
                        ? 'Tulis ulang'
                        : 'Simpan ${items.length} transaksi',
                busy: _busy,
                error: _error,
                onPressed: items == null
                    ? _read
                    : items.isEmpty
                        ? () => setState(() => _items = null)
                        : _save),
            child: items == null ? _writing(context) : _review(context, items)));
  }

  Widget _writing(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
            controller: _text,
            enabled: !_busy,
            autofocus: true,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            minLines: 4,
            maxLines: 8,
            maxLength: _maxLength,
            textCapitalization: TextCapitalization.sentences,
            // Hitungan huruf baru berguna mendekati batasnya.
            buildCounter: (_,
                    {required currentLength, required isFocused, maxLength}) =>
                currentLength > _maxLength - 200
                    ? Text('$currentLength/$_maxLength')
                    : null,
            decoration: const InputDecoration(
                labelText: 'Catatan',
                alignLabelWithHint: true,
                hintText: 'Kopi 25 ribu, parkir 5 ribu, '
                    'kemarin terima gaji 4,5 juta',
                hintMaxLines: 4)),
        const SizedBox(height: AppSpace.md),
        Text(
            _busy
                ? 'Tebby sedang membaca catatan. Biasanya kurang dari setengah menit.'
                : 'Catatan ini dan nama kategori kantong dikirim ke layanan AI '
                    '(${Uri.tryParse(SessionStore.instance.aiHost)?.host ?? ''}). '
                    'Belum ada yang disimpan sebelum Anda menyetujuinya.',
            style: Theme.of(context).textTheme.bodySmall)
      ]);

  Widget _review(BuildContext context, List<QuickEntryItem> items) {
    final text = Theme.of(context).textTheme;
    num sum(int direction) => items
        .where((item) => item.direction == direction)
        .fold<num>(0, (total, item) => total + item.amount);
    if (items.isEmpty) {
      return const EmptyState(
          icon: Icons.playlist_remove_rounded,
          text: 'Semua baris sudah dibuang.');
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Belum disimpan. AI bisa salah baca, jadi periksa nominal dan '
          'kategorinya. Ketuk baris untuk mengubah.',
          style: text.bodySmall),
      const SizedBox(height: AppSpace.md),
      RowGroup(children: [
        for (final item in items)
          AppRow(
              leading: MenuIcon(
                  icon: categoryIcon(_category(item),
                      income: item.direction == 1),
                  color: toneColor(
                      context, item.direction == 1 ? 'income' : 'expense')),
              title: item.name.isEmpty ? 'Tanpa nama' : item.name,
              subtitle: '${_category(item)} · '
                  '${fmtDate(item.date.toIso8601String())}',
              value: '${item.direction == 1 ? '+' : '−'}'
                  '${fmtMoney(item.amount, wrap: true)}',
              valueColor:
                  item.direction == 1 ? toneColor(context, 'income') : null,
              onTap: _busy ? null : () => _edit(item),
              trailing: IconButton(
                  tooltip: 'Buang ${item.name}',
                  onPressed:
                      _busy ? null : () => setState(() => items.remove(item)),
                  icon: Icon(Icons.close_rounded,
                      color: Theme.of(context).colorScheme.onSurfaceVariant)))
      ]),
      const SizedBox(height: AppSpace.md),
      Text(
          [
            if (sum(2) > 0) 'Pengeluaran ${fmtMoney(sum(2))}',
            if (sum(1) > 0) 'Pemasukan ${fmtMoney(sum(1))}'
          ].join(' · '),
          style: text.titleSmall)
    ]);
  }
}
