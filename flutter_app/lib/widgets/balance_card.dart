import 'package:flutter/material.dart';
import '../theme.dart';
import '../util/format.dart';
import 'common.dart';

/// Saldo di latar hijau atau navy, dengan tombol sembunyikan.
class HeroAmount extends StatelessWidget {
  final String label;
  final Object? amount;
  final bool private;
  const HeroAmount(
      {super.key,
      required this.label,
      required this.amount,
      this.private = true});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final hidden = private && BalancePrivacy.hidden(context);
    final shown = amount == null ? 'Belum tersedia' : fmtMoney(amount);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: Text(label,
                style: text.labelMedium?.copyWith(color: AppColors.heroMuted))),
        if (private) const BalanceToggle(),
      ]),
      if (!private) const SizedBox(height: AppSpace.xs),
      // Angka panjang mengecil, tidak terpotong ke baris kedua.
      FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(hidden ? '••••••••' : shown,
              semanticsLabel: hidden ? 'Saldo disembunyikan' : '$label $shown',
              style: text.displaySmall?.copyWith(
                  color: Colors.white,
                  fontFeatures: const [FontFeature.tabularFigures()]))),
    ]);
  }
}

/// Saldo semua kantong dan tiga cara mencatat.
class BalanceCard extends StatelessWidget {
  final String label;
  final Object? amount;
  final VoidCallback? onCreate, onQuickEntry, onTransfer;
  const BalanceCard(
      {super.key,
      required this.label,
      required this.amount,
      this.onCreate,
      this.onQuickEntry,
      this.onTransfer});

  @override
  Widget build(BuildContext context) => HeroCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        HeroAmount(label: label, amount: amount),
        if (onCreate != null || onQuickEntry != null || onTransfer != null) ...[
          const SizedBox(height: AppSpace.xl),
          AdaptiveTiles(minWidth: 88, gap: AppSpace.sm, children: [
            if (onCreate != null)
              _BalanceAction(
                  label: 'Catat kas',
                  icon: Icons.add_rounded,
                  onPressed: onCreate!,
                  primary: true),
            if (onQuickEntry != null)
              _BalanceAction(
                  label: 'Dengan AI',
                  icon: Icons.auto_awesome_outlined,
                  onPressed: onQuickEntry!),
            if (onTransfer != null)
              _BalanceAction(
                  label: 'Transfer',
                  icon: Icons.swap_horiz_rounded,
                  onPressed: onTransfer!),
          ])
        ],
      ]));
}

class _BalanceAction extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool primary;
  const _BalanceAction(
      {required this.label,
      required this.icon,
      required this.onPressed,
      this.primary = false});
  @override
  Widget build(BuildContext context) => FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
          foregroundColor: primary ? AppColors.navy : Colors.white,
          backgroundColor:
              primary ? AppColors.gold : Colors.white.withValues(alpha: .12),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.xs, vertical: AppSpace.md)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 22),
        const SizedBox(height: AppSpace.xs),
        Text(label,
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .labelMedium
                ?.copyWith(color: primary ? AppColors.navy : Colors.white)),
      ]));
}
