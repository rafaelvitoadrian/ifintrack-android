import 'package:flutter/material.dart';
import '../theme.dart';
import '../util/format.dart';
import 'common.dart';

class BalanceCard extends StatelessWidget {
  final Map<String, dynamic> account;
  final bool hidden;
  final VoidCallback onToggle;
  final VoidCallback onPick;
  final VoidCallback? onCreate;
  final VoidCallback? onAccounts;
  final VoidCallback? onReport;
  const BalanceCard(
      {super.key,
      required this.account,
      required this.hidden,
      required this.onToggle,
      required this.onPick,
      this.onCreate,
      this.onAccounts,
      this.onReport});

  @override
  Widget build(BuildContext context) {
    final dark = isDarkMode(context);
    return HeroCard(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: Text('Saldo kantong aktif',
                style: TextStyle(
                    color: dark ? AppColors.gold : const Color(0xFFBBDECF),
                    fontSize: 12,
                    fontWeight: FontWeight.w600))),
        IconButton(
            tooltip: hidden ? 'Tampilkan saldo' : 'Sembunyikan saldo',
            onPressed: onToggle,
            style: IconButton.styleFrom(
                foregroundColor: dark ? AppColors.amber : Colors.white,
                backgroundColor: Colors.white.withValues(alpha: .07)),
            icon: Icon(
                hidden
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 20)),
      ]),
      const SizedBox(height: 4),
      Semantics(
          label: hidden
              ? 'Saldo disembunyikan'
              : 'Saldo ${fmtMoney(account['saldo'])}',
          excludeSemantics: true,
          child: Text(
              hidden ? '••••••••' : fmtMoney(account['saldo'], wrap: true),
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1,
                  fontFeatures: [FontFeature.tabularFigures()]))),
      const SizedBox(height: 12),
      Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
              style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.white.withValues(alpha: .1),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 12)),
              onPressed: onPick,
              icon: const Icon(Icons.account_balance_wallet_outlined, size: 17),
              label: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(
                    child: Text(
                        '${account['name'] ?? 'Kantong'}${account['accountNumber'] == null ? '' : ' · ${account['accountNumber']}'}',
                        style: const TextStyle(fontSize: 12),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 6),
                const Icon(Icons.expand_more_rounded, size: 18),
              ]))),
      if (onCreate != null || onAccounts != null || onReport != null) ...[
        const SizedBox(height: 16),
        Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
                color: dark
                    ? AppColors.bgDark.withValues(alpha: .5)
                    : Colors.white.withValues(alpha: .07),
                borderRadius: BorderRadius.circular(16)),
            child: AdaptiveTiles(minWidth: 78, children: [
              if (onCreate != null)
                _BalanceAction(
                    label: 'Catat kas',
                    icon: Icons.add_circle_outline,
                    onPressed: onCreate!,
                    highlighted: true),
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
            ])),
      ],
    ]));
  }
}

class _BalanceAction extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool highlighted;
  const _BalanceAction(
      {required this.label,
      required this.icon,
      required this.onPressed,
      this.highlighted = false});
  @override
  Widget build(BuildContext context) {
    final dark = isDarkMode(context);
    return FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
            foregroundColor:
                highlighted && dark ? AppColors.navy : Colors.white,
            backgroundColor: highlighted
                ? (dark ? AppColors.amber : const Color(0xFF186A54))
                : Colors.white.withValues(alpha: .08),
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 12),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10))),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 23),
          const SizedBox(height: 6),
          Text(label,
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ]));
  }
}
