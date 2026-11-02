/// widgets/brand.dart - Aset visual brand iFintract (dari folder referensi/).
///
/// Logo: daun + panah naik di dalam bentuk memagari, mengikuti iFintract.jpeg.
/// Digambar dengan CustomPainter supaya tajam di semua densitas dan tidak
/// menambah ukuran APK (tanpa PNG/SVG).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Mark logo iFintract: bentuk daun + panah pertumbuhan.
class IfinMark extends StatelessWidget {
  final double size;
  final Color? leafColor;
  final Color? leafDark;
  final Color? arrowColor;
  final Color? dotColor;

  const IfinMark({
    super.key,
    this.size = 40,
    this.leafColor,
    this.leafDark,
    this.arrowColor,
    this.dotColor,
  });

  @override
  Widget build(BuildContext context) {
    final dark = isDarkMode(context);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _IfinMarkPainter(
          leaf: leafColor ?? (dark ? AppColors.green300 : AppColors.green700),
          leafDark: leafDark ??
              leafColor?.withValues(alpha: 0.85) ??
              (dark ? AppColors.green700 : AppColors.green900),
          arrow: arrowColor ?? AppColors.gold,
          dot: dotColor ?? AppColors.gold,
        ),
      ),
    );
  }
}

class _IfinMarkPainter extends CustomPainter {
  final Color leaf, leafDark, arrow, dot;
  _IfinMarkPainter(
      {required this.leaf,
      required this.leafDark,
      required this.arrow,
      required this.dot});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    canvas.save();
    canvas.scale(w / 100, h / 100);
    canvas.drawCircle(
        const Offset(27, 17), 12, Paint()..color = dot.withValues(alpha: .15));
    canvas.drawCircle(
        const Offset(27, 17),
        9,
        Paint()
          ..shader =
              RadialGradient(colors: [Color.lerp(dot, Colors.white, .45)!, dot])
                  .createShader(const Rect.fromLTWH(18, 8, 18, 18)));
    final left = Path()
      ..moveTo(35, 31)
      ..cubicTo(9, 26, 4, 55, 11, 71)
      ..cubicTo(26, 66, 39, 49, 35, 31)
      ..close();
    canvas.drawPath(left, Paint()..color = leafDark);
    final top = Path()
      ..moveTo(40, 48)
      ..cubicTo(38, 21, 57, 9, 73, 5)
      ..cubicTo(87, 28, 53, 36, 40, 48)
      ..close();
    final leafPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color.lerp(leaf, AppColors.green300, .45)!, leaf],
      ).createShader(const Rect.fromLTWH(10, 5, 70, 85));
    canvas.drawPath(top, leafPaint);
    final bottom = Path()
      ..moveTo(13, 77)
      ..cubicTo(31, 77, 47, 47, 65, 42)
      ..cubicTo(78, 69, 46, 98, 20, 84)
      ..close();
    canvas.drawPath(bottom, leafPaint);
    canvas.drawPath(
        Path()
          ..moveTo(25, 78)
          ..quadraticBezierTo(44, 72, 57, 53),
        Paint()
          ..color = Colors.white.withValues(alpha: .28)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round);
    final arrowStroke = Paint()
      ..color = arrow
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
        Path()
          ..moveTo(66, 66)
          ..cubicTo(77, 53, 78, 43, 81, 32)
          ..moveTo(73, 35)
          ..lineTo(83, 27)
          ..lineTo(85, 39),
        arrowStroke);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _IfinMarkPainter old) =>
      old.leaf != leaf ||
      old.leafDark != leafDark ||
      old.arrow != arrow ||
      old.dot != dot;
}

/// Logo + wordmark horizontal (untuk header/login).
class IfinWordmark extends StatelessWidget {
  final double markSize;
  final String title;
  final String? subtitle;
  final bool light; // true = teks putih (di atas gradient gelap)

  const IfinWordmark({
    super.key,
    this.markSize = 42,
    this.title = 'iFintract',
    this.subtitle,
    this.light = false,
  });

  @override
  Widget build(BuildContext context) {
    final textColor =
        light ? Colors.white : Theme.of(context).colorScheme.onSurface;
    final mutedColor = light
        ? Colors.white.withValues(alpha: 0.72)
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: markSize,
        height: markSize,
        decoration: BoxDecoration(
          color: light
              ? Colors.white.withValues(alpha: 0.14)
              : AppColors.green900.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(markSize * 0.30),
        ),
        padding: EdgeInsets.all(markSize * 0.14),
        child: IfinMark(
          size: markSize * 0.72,
          leafColor: light ? AppColors.green300 : null,
          leafDark: light ? const Color(0xFF62B995) : null,
          arrowColor: light ? AppColors.gold : null,
          dotColor: light ? AppColors.gold : null,
        ),
      ),
      const SizedBox(width: 11),
      Flexible(
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: markSize * 0.42,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              height: 1.1,
              color: textColor,
            ),
          ),
          if (subtitle != null)
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: markSize * 0.24,
                fontWeight: FontWeight.w400,
                letterSpacing: 1.2,
                color: mutedColor,
              ),
            ),
        ],
      )),
    ]);
  }
}

/// Ornamen daun transparan untuk latar hero (seperti ilustrasi showcase).
class LeafBackdrop extends StatelessWidget {
  final double size;
  final Color color;
  final double rotation;
  const LeafBackdrop({
    super.key,
    this.size = 180,
    this.color = const Color(0x22FFFFFF),
    this.rotation = -0.5,
  });

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: rotation,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _LeafPainter(color)),
      ),
    );
  }
}

class _LeafPainter extends CustomPainter {
  final Color color;
  _LeafPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final p = Paint()..color = color;
    final path = Path()
      ..moveTo(w * 0.5, h * 0.02)
      ..cubicTo(w * 0.95, h * 0.25, w * 0.95, h * 0.72, w * 0.5, h * 0.98)
      ..cubicTo(w * 0.05, h * 0.72, w * 0.05, h * 0.25, w * 0.5, h * 0.02)
      ..close();
    canvas.drawPath(path, p);
    // Tulang daun.
    final vein = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.012;
    canvas.drawLine(Offset(w * 0.5, h * 0.05), Offset(w * 0.5, h * 0.95), vein);
    for (var i = 1; i <= 4; i++) {
      final t = 0.18 + i * 0.15;
      canvas.drawLine(
        Offset(w * 0.5, h * t),
        Offset(w * (0.5 - 0.22 + i * 0.03), h * (t + 0.10)),
        vein,
      );
      canvas.drawLine(
        Offset(w * 0.5, h * t),
        Offset(w * (0.5 + 0.22 - i * 0.03), h * (t + 0.10)),
        vein,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LeafPainter old) => old.color != color;
}

/// Donut chart ringan (tanpa dependency chart) untuk ringkasan kategori.
class DonutChart extends StatelessWidget {
  final List<({String label, double value, Color color})> slices;
  final double size;
  final double thickness;
  final Widget? center;
  const DonutChart({
    super.key,
    required this.slices,
    this.size = 132,
    this.thickness = 16,
    this.center,
  });

  @override
  Widget build(BuildContext context) {
    final total = slices.fold<double>(0, (s, e) => s + e.value);
    // RepaintBoundary: chart hanya digambar ulang saat datanya berubah,
    // tidak setiap kali daftar di sekitarnya scroll.
    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter:
              _DonutPainter(slices: slices, total: total, thickness: thickness),
          child: Center(child: center),
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<({String label, double value, Color color})> slices;
  final double total;
  final double thickness;
  _DonutPainter(
      {required this.slices, required this.total, required this.thickness});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
        center: size.center(Offset.zero), radius: (size.width - thickness) / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness
      ..color = Colors.black.withValues(alpha: 0.06);
    canvas.drawCircle(rect.center, rect.width / 2, base);

    if (total <= 0) return;
    var start = -math.pi / 2;
    const gap = 0.035;
    for (final s in slices) {
      if (s.value <= 0) continue;
      final sweep = (s.value / total) * (math.pi * 2) - gap;
      if (sweep <= 0) continue;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness
        ..strokeCap = StrokeCap.round
        ..color = s.color;
      canvas.drawArc(rect, start, sweep, false, paint);
      start += sweep + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.total != total || old.slices != slices;
}

/// Bar chart vertikal sederhana (pengganti chart isometrik web).
class MiniBars extends StatelessWidget {
  final List<({String label, double value})> bars;
  final Color color;
  final double height;
  final bool showLabels;
  const MiniBars({
    super.key,
    required this.bars,
    this.color = AppColors.green700,
    this.height = 120,
    this.showLabels = true,
  });

  @override
  Widget build(BuildContext context) {
    if (bars.isEmpty) return const SizedBox.shrink();
    final maxV =
        bars.map((b) => b.value).fold<double>(0, (a, b) => a > b ? a : b);
    return RepaintBoundary(
      child: SizedBox(
        height: height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < bars.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Flexible(
                        child: FractionallySizedBox(
                          heightFactor: maxV <= 0
                              ? 0.04
                              : (bars[i].value / maxV).clamp(0.04, 1.0),
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  color,
                                  color.withValues(alpha: 0.55),
                                ],
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ),
                      if (showLabels) ...[
                        const SizedBox(height: 6),
                        Text(
                          bars[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Paints across the card's actual bounds; no bitmap decode or network fetch.
class BalanceBackdrop extends CustomPainter {
  const BalanceBackdrop();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final wave = Path()
      ..moveTo(w * .40, h)
      ..cubicTo(w * .88, h * .86, w * .60, h * .24, w, 0)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
        wave, Paint()..color = Colors.white.withValues(alpha: .065));
    final lower = Path()
      ..moveTo(0, h * .84)
      ..cubicTo(w * .42, h * 1.12, w * .72, h * .40, w, h * .44)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
        lower, Paint()..color = AppColors.green300.withValues(alpha: .10));
    canvas.drawCircle(
        Offset(w * .93, h * .20),
        h * .26,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = AppColors.gold.withValues(alpha: .18));
  }

  @override
  bool shouldRepaint(covariant BalanceBackdrop oldDelegate) => false;
}

/// Equal icon bounds and a centered glyph, shared by menus and report rows.
class MenuIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  const MenuIcon({super.key, required this.icon, required this.color});
  @override
  Widget build(BuildContext context) {
    final dark = isDarkMode(context);
    final foreground = Color.lerp(
        color, dark ? Colors.white : AppColors.textLight, dark ? .3 : .2)!;
    return ExcludeSemantics(
      child: SizedBox.square(
          dimension: 44,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color.withValues(alpha: dark ? .2 : .09),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: color.withValues(alpha: .14)),
            ),
            child: Center(child: Icon(icon, size: 22, color: foreground)),
          )),
    );
  }
}
