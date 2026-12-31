import 'package:flutter/material.dart';

import '../service/access_store.dart';
import '../service/ai_chat_service.dart' show newMessageId;
import '../service/api.dart';
import '../store/app_store.dart';
import '../theme.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart';
import 'app_sheet.dart';
import 'common.dart';
import 'form_fields.dart';

bool get canTransfer =>
    AppStore.instance.accountsTotal > 1 &&
    AccessStore.instance.can('transaksi', 'initiate');

/// Memindahkan uang antara dua kantong sendiri; true bila tercatat.
/// [from] kosong berarti kantong aktif.
Future<bool> showTransferSheet(BuildContext context, {int? from}) async {
  final messenger = ScaffoldMessenger.of(context);
  final hidden = BalancePrivacy.hidden(context);
  final List<Map<String, dynamic>> pockets;
  try {
    pockets = await AppStore.instance.loadAll();
  } on Object catch (e) {
    if (context.mounted) showSnack(context, '$e', error: true);
    return false;
  }
  int id(Map<String, dynamic> pocket) => toNum(pocket['id'])!.toInt();
  if (!context.mounted || pockets.length < 2) return false;
  // Satu ID per formulir: mencoba lagi tidak pernah mencatat transfer dua kali.
  final requestId = newMessageId();
  final wanted = from ?? AppStore.instance.activeAccountId;
  var source = pockets.map(id).firstWhere((v) => v == wanted,
      orElse: () => id(pockets.first));
  var target = pockets.map(id).firstWhere((v) => v != source);
  var date = DateTime.now();
  final amount = TextEditingController();
  final fee = TextEditingController();
  final note = TextEditingController();

  Widget pocketField(String label, int value, ValueChanged<int> onChanged,
          [String? Function(int?)? validator]) =>
      DropdownButtonFormField<int>(
          isExpanded: true,
          initialValue: value,
          validator: validator,
          style: Theme.of(context).textTheme.bodyMedium,
          borderRadius: BorderRadius.circular(AppRadius.md),
          decoration: InputDecoration(labelText: label),
          items: [
            for (final pocket in pockets)
              DropdownMenuItem(
                  value: id(pocket),
                  child: Row(children: [
                    Expanded(
                        child: Text('${pocket['name'] ?? 'Kantong'}',
                            overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: AppSpace.sm),
                    Text(hidden ? '••••••' : fmtMoney(pocket['saldo']),
                        style: Theme.of(context).textTheme.bodySmall)
                  ]))
          ],
          onChanged: (v) => onChanged(v!));

  final saved = await showFormSheet(context,
      title: 'Transfer antar kantong',
      subtitle: 'Saldo kedua kantong berubah, laporan tidak.',
      submitLabel: 'Transfer',
      children: [
        AmountField(controller: amount, label: 'Nominal transfer'),
        pocketField('Dari kantong', source, (v) => source = v),
        pocketField('Ke kantong', target, (v) => target = v,
            (v) => v == source ? 'Pilih dua kantong yang berbeda.' : null),
        DateField(initial: date, onChanged: (v) => date = v),
        TextFormField(
            controller: fee,
            validator: (v) => (v ?? '').trim().isEmpty ||
                    (parseAmount(v!) ?? -1) >= 0
                ? null
                : 'Isi angka, atau kosongkan.',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
                labelText: 'Biaya transfer (opsional)',
                prefixText: 'Rp ',
                helperText: 'Dicatat sebagai pengeluaran kantong asal',
                helperMaxLines: 2)),
        TextField(
            controller: note,
            decoration: const InputDecoration(labelText: 'Catatan (opsional)'),
            textCapitalization: TextCapitalization.sentences),
      ],
      onSubmit: () async {
        final cost = parseAmount(fee.text) ?? 0;
        await api.createTransfer(
            requestId: requestId,
            from: source,
            to: target,
            nominal: parseAmount(amount.text)!,
            fee: cost > 0 ? cost : null,
            description: note.text,
            date: date);
        return true;
      });
  if (!saved) return false;
  for (final pocket in {source, target}) {
    AppStore.instance.invalidateData('$pocket');
  }
  messenger.showSnackBar(const SnackBar(
      content: Text('Transfer dicatat di kedua kantong.')));
  return true;
}
