import 'package:flutter/material.dart';

import '../theme.dart';
import '../util/budget.dart';
import '../util/format.dart';
import 'brand.dart' show MenuIcon;
import 'category_selector.dart' show categoryIcon;
import 'common.dart';

/// Pemakaian satu anggaran, dengan keadaannya dalam kalimat.
class BudgetTile extends StatelessWidget {
  final Budget budget;
  final VoidCallback? onTap;

  /// Sebut periodenya, bila daftar mencampur mingguan dan bulanan.
  final bool showPeriod;
  const BudgetTile(
      {super.key, required this.budget, this.onTap, this.showPeriod = false});

  @override
  Widget build(BuildContext context) {
    final (:tone, text: message) = budget.status;
    final color = toneColor(context, tone);
    final text = Theme.of(context).textTheme;
    final amounts = '${fmtMoney(budget.spent)} dari ${fmtMoney(budget.amount)}';
    return AppRow(
        onTap: onTap,
        leading: MenuIcon(
            icon: budget.categoryId == null
                ? Icons.account_balance_wallet_outlined
                : categoryIcon(budget.name, income: false),
            color: color),
        title: budget.name,
        subtitle: showPeriod
            ? '${budgetPeriods[budget.period]!.now}, $amounts'
            : amounts,
        // Pada huruf besar kedua nominal tetap terbaca utuh.
        subtitleLines: 4,
        value: '${(budget.used * 100).round()}%',
        below: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ShareBar(share: budget.used, color: color),
          const SizedBox(height: AppSpace.sm),
          Text(message,
              style: text.bodySmall
                  ?.copyWith(color: tone == 'income' ? null : color))
        ]));
  }
}
