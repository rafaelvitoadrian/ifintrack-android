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

class BalanceCard extends StatelessWidget {
  final Map<String, dynamic> account;
  final VoidCallback? onCreate;
  final VoidCallback? onAccounts;
  final VoidCallback? onReport;
  const BalanceCard(
      {super.key,
      required this.account,
      this.onCreate,
      this.onAccounts,
      this.onReport});

  @override
  Widget build(BuildContext context) => HeroCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        HeroAmount(label: 'Saldo kantong aktif', amount: account['saldo']),
        if (onCreate != null || onAccounts != null || onReport != null) ...[
          const SizedBox(height: AppSpace.xl),
          AdaptiveTiles(minWidth: 88, gap: AppSpace.sm, children: [
            if (onCreate != null)
              _BalanceAction(
                  label: 'Catat kas',
                  icon: Icons.add_rounded,
                  onPressed: onCreate!,
                  primary: true),
            if (onAccounts != null)
              _BalanceAction(
                  label: 'Kantong',
                  icon: Icons.account_balance_wallet_outlined,
                  onPressed: onAccounts!),
            if (onReport != null)
              _BalanceAction(
                  label: 'Analisis',
                  icon: Icons.query_stats_rounded,
                  onPressed: onReport!),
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
