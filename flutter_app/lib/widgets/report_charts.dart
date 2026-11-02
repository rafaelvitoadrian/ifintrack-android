import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../theme.dart';
import '../util/format.dart';
import '../util/report_model.dart';

Color reportCategoryColor(int index) =>
    AppColors.chips[index % AppColors.chips.length];

class ReportDonut extends StatelessWidget {
  final List<ReportCategory> categories;
  final num total;
  final String label;
  const ReportDonut(
      {super.key,
      required this.categories,
      required this.total,
      required this.label});

  @override
  Widget build(BuildContext context) {
    final values = categories.take(6).map((c) => c.amount.toDouble()).toList();
    if (categories.length > 6)
      values
          .add(categories.skip(6).fold<double>(0, (sum, c) => sum + c.amount));
    return Semantics(
      label:
          '$label, ${fmtMoney(total)}. ${categories.length} kategori. Rincian tersedia di bawah grafik.',
      image: true,
      child: ExcludeSemantics(
          child: SizedBox(
              height: 184,
              child: Center(
                child: SizedBox.square(
                    dimension: 180,
                    child: Stack(alignment: Alignment.center, children: [
                      Positioned.fill(
                          child: CustomPaint(
                              painter: _DonutPainter(
                                  values, Theme.of(context).dividerColor))),
                      SizedBox(
                          width: 112,
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                            Text('${categories.length}',
                                style:
                                    Theme.of(context).textTheme.headlineSmall),
                            Text('kategori',
                                style: Theme.of(context).textTheme.bodySmall,
                                textAlign: TextAlign.center),
                          ])),
                    ])),
              ))),
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<double> values;
  final Color emptyColor;
  _DonutPainter(this.values, this.emptyColor);
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCenter(
        center: size.center(Offset.zero),
        width: size.width - 28,
        height: size.height - 28);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 24;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = emptyColor);
    final total = values.fold<double>(0, (sum, value) => sum + value);
    if (total <= 0) return;
    var angle = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = values[i] / total * math.pi * 2;
      canvas.drawArc(rect, angle, math.max(0, sweep - 0.025), false,
          paint..color = reportCategoryColor(i));
      angle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.values != values || old.emptyColor != emptyColor;
}

class ReportTrend extends StatelessWidget {
  final List<ReportBucket> buckets;
  final int? direction;
  const ReportTrend({super.key, required this.buckets, this.direction});

  @override
  Widget build(BuildContext context) {
    if (buckets.isEmpty)
      return const Padding(
          padding: EdgeInsets.all(20),
          child: Text('Belum ada transaksi bertanggal untuk grafik.'));
    final maximum = buckets.fold<double>(
        1,
        (v, b) => math.max(
            v,
            direction == null
                ? math.max(b.income, b.expense).toDouble()
                : b.value(direction!).toDouble()));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 16, runSpacing: 6, children: [
        if (direction == null || direction == 1)
          const _Legend(color: AppColors.income, label: 'Pemasukan'),
        if (direction == null || direction == 2)
          const _Legend(color: AppColors.expense, label: 'Pengeluaran'),
      ]),
      const SizedBox(height: 12),
      Text('Skala maksimum ${compactMoney(maximum)}',
          style: Theme.of(context).textTheme.labelSmall),
      const SizedBox(height: 6),
      SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final bucket in buckets)
              SizedBox(
                  width: 64,
                  child: Column(children: [
                    Semantics(
                      label:
                          '${bucket.label}: pemasukan ${fmtMoney(bucket.income)}, pengeluaran ${fmtMoney(bucket.expense)}',
                      child: Tooltip(
                        triggerMode: TooltipTriggerMode.tap,
                        message:
                            '${bucket.label}\nPemasukan ${fmtMoney(bucket.income)}\nPengeluaran ${fmtMoney(bucket.expense)}',
                        child: SizedBox(
                            height: 126,
                            child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  if (direction == null || direction == 1)
                                    _bar(bucket.income, maximum,
                                        AppColors.income),
                                  if (direction == null)
                                    const SizedBox(width: 4),
                                  if (direction == null || direction == 2)
                                    _bar(bucket.expense, maximum,
                                        AppColors.expense),
                                ])),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(bucket.label,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.labelSmall),
                  ])),
          ])),
      const SizedBox(height: 10),
      Text('Ketuk batang untuk nilai lengkap · Geser untuk periode lainnya',
          style: Theme.of(context).textTheme.labelSmall),
    ]);
  }

  Widget _bar(num amount, double maximum, Color color) => Container(
        width: direction == null ? 18 : 32,
        height: amount == 0 ? 2 : math.max(3, amount / maximum * 120),
        decoration: BoxDecoration(
            color: amount == 0 ? color.withValues(alpha: 0.15) : color,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(5))),
      );
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;
  const _Legend({required this.color, required this.label});
  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ]);
}
