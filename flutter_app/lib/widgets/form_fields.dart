import 'package:flutter/material.dart';

import '../theme.dart';
import '../util/columnar.dart' show toNum;

/// "10.500,5" menjadi 10500.5; null bila bukan angka.
num? parseAmount(String text) {
  final value = toNum(text.trim().replaceAll('.', '').replaceAll(',', '.'));
  return value == null || !value.isFinite ? null : value;
}

String amountText(num? value) => '${value ?? ''}'.replaceAll('.', ',');

/// Nominal besar yang menjadi isian utama sebuah formulir.
class AmountField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  const AmountField({super.key, required this.controller, required this.label});

  static String? positive(String? text) =>
      (parseAmount(text ?? '') ?? 0) > 0 ? null : 'Nominal harus lebih dari 0.';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.headlineMedium
        ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final quiet = style?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return TextFormField(
        controller: controller,
        validator: positive,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: style,
        decoration: InputDecoration(
            hintText: '0',
            hintStyle: quiet,
            labelText: label,
            floatingLabelBehavior: FloatingLabelBehavior.always,
            prefixText: 'Rp ',
            prefixStyle: quiet));
  }
}

/// Isian yang membuka pemilih, misalnya tanggal.
class PickerField extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final VoidCallback onTap;
  const PickerField(
      {super.key,
      required this.label,
      required this.icon,
      required this.value,
      required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: onTap,
      child: InputDecorator(
          decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
          child: Text(value, style: Theme.of(context).textTheme.bodyMedium)));
}

/// Tanggal kalender. Jam pada [initial] dipertahankan.
class DateField extends StatefulWidget {
  final DateTime initial;
  final ValueChanged<DateTime> onChanged;
  const DateField({super.key, required this.initial, required this.onChanged});
  @override
  State<DateField> createState() => _DateFieldState();
}

class _DateFieldState extends State<DateField> {
  late DateTime _date = widget.initial;

  Future<void> _pick() async {
    final picked = await showDatePicker(
        context: context,
        initialDate: _date,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100));
    if (picked == null || !mounted) return;
    setState(() => _date = DateTime(
        picked.year, picked.month, picked.day, _date.hour, _date.minute));
    widget.onChanged(_date);
  }

  @override
  Widget build(BuildContext context) => PickerField(
      label: 'Tanggal',
      icon: Icons.calendar_today_rounded,
      value: slashDate(_date),
      onTap: _pick);
}

String slashDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
