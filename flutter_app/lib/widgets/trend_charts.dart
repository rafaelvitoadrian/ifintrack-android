import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';
import '../util/format.dart';
import '../util/overview_model.dart';

/// Nama garis di samping contoh garisnya, jadi tidak bergantung pada warna.
class LineLegend extends StatelessWidget {
  final Color color;
  final String label;
  final bool dashed;
  const LineLegend(
      {super.key,
      required this.color,
      required this.label,
      this.dashed = false});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        CustomPaint(
            size: const Size(AppSpace.lg, 2),
            painter: _LegendPainter(color, dashed)),
        const SizedBox(width: AppSpace.sm),
        Flexible(
            child: Text(label, style: Theme.of(context).textTheme.bodySmall))
      ]);
}

class _LegendPainter extends CustomPainter {
  final Color color;
  final bool dashed;
  const _LegendPainter(this.color, this.dashed);
  @override
  void paint(Canvas canvas, Size size) => _line(
      canvas,
      [Offset(0, size.height / 2), Offset(size.width, size.height / 2)],
      color,
      dashed);
  @override
  bool shouldRepaint(_LegendPainter old) =>
      old.color != color || old.dashed != dashed;
}

/// Garis 2 px; putus-putus untuk pembanding.
void _line(Canvas canvas, List<Offset> points, Color color, bool dashed) {
  if (points.length < 2) return;
  final paint = Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;
  final path = Path()..addPolygon(points, false);
  if (!dashed) return canvas.drawPath(path, paint);
  for (final metric in path.computeMetrics()) {
    for (var at = 0.0; at < metric.length; at += 8) {
      canvas.drawPath(metric.extractPath(at, at + 3), paint);
    }
  }
}

void _label(Canvas canvas, String text, TextStyle style, TextScaler scaler,
    Offset at, double width,
    {double align = 0}) {
  final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler)
    ..layout();
  painter.paint(
      canvas,
      Offset(
          (at.dx - painter.width * align)
              .clamp(0, math.max(0, width - painter.width))
              .toDouble(),
          at.dy));
  painter.dispose();
}

/// Ruang gambar yang memberi tahu titik mana yang disentuh. Geser mendatar
/// menelusuri titik; gulir tegak tetap milik layar.
class _Scrubber extends StatelessWidget {
  final int count;
  final String semantics;
  final ValueChanged<int> onSelected;

  /// Titik pertama dan terakhir di tepi (garis), atau di tengah ruasnya (batang).
  final bool edges;
  final CustomPainter painter;
  const _Scrubber(
      {required this.count,
      required this.semantics,
      required this.onSelected,
      required this.edges,
      required this.painter});

  @override
  Widget build(BuildContext context) => Semantics(
      label: semantics,
      image: true,
      child: LayoutBuilder(builder: (context, box) {
        void select(Offset at) {
          final share = at.dx / box.maxWidth;
          final index =
              edges ? (share * (count - 1)).round() : (share * count).floor();
          onSelected(index.clamp(0, count - 1));
        }

        return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) => select(details.localPosition),
            onHorizontalDragStart: (details) => select(details.localPosition),
            onHorizontalDragUpdate: (details) => select(details.localPosition),
            child: RepaintBoundary(
                child: SizedBox(
                    height: 132 + MediaQuery.textScalerOf(context).scale(16) * 2,
                    width: double.infinity,
                    child: CustomPaint(painter: painter))));
      }));
}

/// Jumlah berjalan bulan ini terhadap rata-rata tiga bulan sebelumnya.
class MonthTrend extends StatefulWidget {
  final List<TrendPoint> points;
  final String label;
  final Color color;
  const MonthTrend(
      {super.key,
      required this.points,
      required this.label,
      required this.color});
  @override
  State<MonthTrend> createState() => _MonthTrendState();
}

class _MonthTrendState extends State<MonthTrend> {
  int? _selected;

  @override
  void didUpdateWidget(MonthTrend old) {
    super.didUpdateWidget(old);
    if (old.points != widget.points) _selected = null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final points = widget.points;
    final selected = _selected == null ? null : points[_selected!];
    final last = points.lastWhere((p) => p.total != null);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (selected == null)
        Wrap(spacing: AppSpace.lg, runSpacing: AppSpace.xs, children: [
          LineLegend(color: widget.color, label: 'Bulan ini'),
          LineLegend(color: muted, label: 'Rata-rata 3 bulan', dashed: true),
        ])
      else
        Text(
            [
              'Sampai ${fmtDate(selected.date.toIso8601String())}',
              if (selected.total != null) fmtMoney(selected.total),
              'rata-rata ${fmtMoney(selected.average)}'
            ].join(' · '),
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurface)),
      const SizedBox(height: AppSpace.sm),
      _Scrubber(
          count: points.length,
          edges: true,
          semantics: '${widget.label} sampai '
              '${fmtDate(last.date.toIso8601String())} ${fmtMoney(last.total)}, '
              'rata-rata 3 bulan sebelumnya ${fmtMoney(last.average)}',
          onSelected: (i) => setState(() => _selected = i),
          painter: _MonthTrendPainter(
              points,
              _selected,
              widget.color,
              muted,
              theme.dividerColor,
              theme.cardTheme.color!,
              theme.textTheme.labelSmall!,
              MediaQuery.textScalerOf(context)))
    ]);
  }
}

class _MonthTrendPainter extends CustomPainter {
  final List<TrendPoint> points;
  final int? selected;
  final Color color, muted, line, surface;
  final TextStyle style;
  final TextScaler scaler;
  _MonthTrendPainter(this.points, this.selected, this.color, this.muted,
      this.line, this.surface, this.style, this.scaler);

  @override
  void paint(Canvas canvas, Size size) {
    final text = scaler.scale(16);
    final top = text + AppSpace.xs, bottom = size.height - text - AppSpace.xs;
    final maximum = points.fold<num>(
        1, (v, p) => math.max(v, math.max(p.total ?? 0, p.average)));
    // Titik ujung tidak terpotong di tepi kartu.
    const inset = AppSpace.xs;
    Offset at(int i, num value) => Offset(
        inset + (size.width - inset * 2) * i / (points.length - 1),
        bottom - (bottom - top) * value / maximum);
    final grid = Paint()..color = line;
    canvas.drawLine(Offset(0, top), Offset(size.width, top), grid);
    canvas.drawLine(Offset(0, bottom), Offset(size.width, bottom), grid);
    _label(canvas, compactMoney(maximum), style, scaler, Offset.zero,
        size.width);
    for (final i in [0, 9, 19, points.length - 1]) {
      _label(canvas, '${i + 1}', style, scaler,
          Offset(at(i, 0).dx, bottom + AppSpace.xs), size.width,
          align: .5);
    }
    _line(canvas, [for (final (i, p) in points.indexed) at(i, p.average)],
        muted, true);
    final done = [
      for (final (i, p) in points.indexed)
        if (p.total != null) at(i, p.total!)
    ];
    _line(canvas, done, color, false);
    void dot(Offset center, Color fill) {
      canvas.drawCircle(center, 6, Paint()..color = surface);
      canvas.drawCircle(center, 4, Paint()..color = fill);
    }

    final index = selected;
    if (index == null) {
      dot(done.last, color);
    } else {
      final x = at(index, 0).dx;
      canvas.drawLine(Offset(x, top), Offset(x, bottom), Paint()..color = muted);
      dot(at(index, points[index].average), muted);
      if (index < done.length) dot(done[index], color);
    }
  }

  @override
  bool shouldRepaint(_MonthTrendPainter old) =>
      old.points != points ||
      old.selected != selected ||
      old.color != color ||
      old.surface != surface ||
      old.scaler != scaler;
}

/// Satu batang per bulan, naik atau turun dari garis nol, dengan garis rata-rata
/// bila [average] diberikan.
class MonthBars extends StatelessWidget {
  final List<({String label, num value})> bars;
  final int selected;
  final ValueChanged<int> onSelected;
  final Color positive, negative;
  final num? average;
  final String semantics;
  const MonthBars(
      {super.key,
      required this.bars,
      required this.selected,
      required this.onSelected,
      required this.positive,
      required this.negative,
      required this.semantics,
      this.average});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Scrubber(
        count: bars.length,
        edges: false,
        semantics: semantics,
        onSelected: onSelected,
        painter: _MonthBarsPainter(
            bars,
            selected,
            positive,
            negative,
            average,
            theme.colorScheme.onSurfaceVariant,
            theme.dividerColor,
            theme.textTheme.labelSmall!,
            MediaQuery.textScalerOf(context)));
  }
}

class _MonthBarsPainter extends CustomPainter {
  final List<({String label, num value})> bars;
  final int selected;
  final Color positive, negative, muted, line;
  final num? average;
  final TextStyle style;
  final TextScaler scaler;
  _MonthBarsPainter(this.bars, this.selected, this.positive, this.negative,
      this.average, this.muted, this.line, this.style, this.scaler);

  @override
  void paint(Canvas canvas, Size size) {
    final text = scaler.scale(16);
    final top = text + AppSpace.xs, bottom = size.height - text - AppSpace.xs;
    final high = bars.fold<num>(average ?? 0, (v, b) => math.max(v, b.value));
    final low = bars.fold<num>(0, (v, b) => math.min(v, b.value));
    final span = high - low == 0 ? 1 : high - low;
    double y(num value) => bottom - (bottom - top) * (value - low) / span;
    final grid = Paint()..color = line;
    if (high > 0) {
      canvas.drawLine(Offset(0, top), Offset(size.width, top), grid);
      _label(canvas, compactMoney(high), style, scaler, Offset.zero, size.width);
    }
    final slot = size.width / bars.length;
    final width = math.min(slot - 2, 32).toDouble();
    // Label sesedikit yang muat, dihitung dari bulan terakhir.
    final every = (scaler.scale(32) / slot).ceil();
    for (final (i, bar) in bars.indexed) {
      final center = slot * (i + .5);
      final color = bar.value < 0 ? negative : positive;
      final from = y(0), to = y(bar.value);
      final rect = Rect.fromLTRB(center - width / 2, math.min(from, to),
          center + width / 2, math.max(from, to));
      const round = Radius.circular(4);
      if (bar.value != 0) {
        canvas.drawRRect(
            bar.value > 0
                ? RRect.fromRectAndCorners(rect, topLeft: round, topRight: round)
                : RRect.fromRectAndCorners(rect,
                    bottomLeft: round, bottomRight: round),
            Paint()..color = i == selected ? color : color.withValues(alpha: .45));
      }
      if ((bars.length - 1 - i) % every == 0) {
        _label(canvas, bar.label, style, scaler,
            Offset(center, bottom + AppSpace.xs), size.width,
            align: .5);
      }
    }
    canvas.drawLine(Offset(0, y(0)), Offset(size.width, y(0)),
        Paint()..color = muted.withValues(alpha: .6));
    if (average case final value?) {
      _line(canvas, [Offset(0, y(value)), Offset(size.width, y(value))], muted,
          true);
    }
  }

  @override
  bool shouldRepaint(_MonthBarsPainter old) =>
      old.bars != bars ||
      old.selected != selected ||
      old.positive != positive ||
      old.scaler != scaler;
}
