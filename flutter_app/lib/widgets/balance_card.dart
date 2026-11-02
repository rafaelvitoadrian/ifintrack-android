import 'package:flutter/material.dart';
import 'depth_motion.dart';

import '../util/format.dart';
import 'common.dart';

class BalanceCard extends StatelessWidget {
  final Map<String, dynamic> account;
  final bool hidden;
  final VoidCallback onToggle;
  final VoidCallback onPick;
  const BalanceCard(
      {super.key,
      required this.account,
      required this.hidden,
      required this.onToggle,
      required this.onPick});

  @override
  Widget build(BuildContext context) => DepthMotion(
          child: HeroCard(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Expanded(
                child: Text('SALDO KANTONG AKTIF',
                    style: TextStyle(
                        color: Color(0xDDFFFFFF),
                        fontSize: 11,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w600))),
            IconButton(
                tooltip: hidden ? 'Tampilkan saldo' : 'Sembunyikan saldo',
                onPressed: onToggle,
                icon: Icon(
                    hidden
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: Colors.white,
                    size: 20)),
          ]),
          const SizedBox(height: 6),
          Semantics(
              label: hidden
                  ? 'Saldo disembunyikan'
                  : 'Saldo ${fmtMoney(account['saldo'])}',
              excludeSemantics: true,
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(hidden ? '••••••••' : fmtMoney(account['saldo']),
                      maxLines: 1,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 32,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -1)))),
          const SizedBox(height: 22),
          Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                  style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: Colors.white.withValues(alpha: .13),
                      minimumSize: const Size(48, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 12)),
                  onPressed: onPick,
                  icon: const Icon(Icons.account_balance_wallet_outlined,
                      size: 18),
                  label: Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(
                        child: Text('${account['name'] ?? 'Kantong'}',
                            maxLines: 2, overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: 6),
                    const Icon(Icons.expand_more_rounded, size: 18),
                  ]))),
          const SizedBox(height: 10),
          Text('${account['accountNumber'] ?? 'Nomor belum tersedia'}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Color(0xBBFFFFFF), fontSize: 11, letterSpacing: 1.2)),
        ]),
      ));
}
