/// Daun dan panah pertumbuhan mengikuti iFintract.jpeg dalam referensi/.
/// CustomPainter menjaga ketajaman lintas densitas tanpa bitmap jaringan.
library;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Mark logo iFintrack: bentuk daun + panah pertumbuhan.
class IfinMark extends StatelessWidget {
  final double size;
  final Color? leafColor;
  final Color? leafDark;
  final Color? arrowColor;
  final Color? dotColor;

  /// 0 = benih, 1 = logo utuh. Lihat [GrowingMark].
  final double progress;

  const IfinMark({
    super.key,
    this.size = 40,
    this.progress = 1,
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
            progress: progress),
      ),
    );
  }
}

class _IfinMarkPainter extends CustomPainter {
  final Color leaf, leafDark, arrow, dot;
  final double progress;
  _IfinMarkPainter(
      {required this.leaf,
      required this.leafDark,
      required this.arrow,
      required this.dot,
      required this.progress});

  /// Bagian [from]..[to] dari animasi, dihaluskan di ujungnya.
  double _part(double from, double to) => AppMotion.easeOut
      .transform(((progress - from) / (to - from)).clamp(0.0, 1.0));

  /// Menggambar [shape] yang membesar dari [origin], tidak pernah dari nol.
  void _grow(Canvas canvas, Offset origin, double t, VoidCallback shape) {
    if (t <= 0) return;
    final scale = .6 + .4 * t;
    canvas
      ..save()
      ..translate(origin.dx, origin.dy)
      ..scale(scale)
      ..translate(-origin.dx, -origin.dy);
    shape();
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    canvas.save();
    canvas.scale(w / 100, h / 100);
    _grow(canvas, const Offset(27, 17), _part(.45, .85), () {
      canvas.drawCircle(const Offset(27, 17), 12,
          Paint()..color = dot.withValues(alpha: .15));
      canvas.drawCircle(
          const Offset(27, 17),
          9,
          Paint()
            ..shader = RadialGradient(
                    colors: [Color.lerp(dot, Colors.white, .45)!, dot])
                .createShader(const Rect.fromLTWH(18, 8, 18, 18)));
    });
    final left = Path()
      ..moveTo(35, 31)
      ..cubicTo(9, 26, 4, 55, 11, 71)
      ..cubicTo(26, 66, 39, 49, 35, 31)
      ..close();
    _grow(canvas, const Offset(12, 72), _part(0, .6),
        () => canvas.drawPath(left, Paint()..color = leafDark));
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
    _grow(canvas, const Offset(40, 48), _part(.15, .75),
        () => canvas.drawPath(top, leafPaint));
    final bottom = Path()
      ..moveTo(13, 77)
      ..cubicTo(31, 77, 47, 47, 65, 42)
      ..cubicTo(78, 69, 46, 98, 20, 84)
      ..close();
    _grow(canvas, const Offset(14, 80), _part(0, .6), () {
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
    });
    final arrowStroke = Paint()
      ..color = arrow
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final shaft = Path()
      ..moveTo(66, 66)
      ..cubicTo(77, 53, 78, 43, 81, 32);
    final drawn = _part(.4, 1);
    if (drawn >= 1) {
      canvas.drawPath(
          shaft
            ..moveTo(73, 35)
            ..lineTo(83, 27)
            ..lineTo(85, 39),
          arrowStroke);
    } else if (drawn > 0) {
      final line = shaft.computeMetrics().first;
      canvas.drawPath(line.extractPath(0, line.length * drawn), arrowStroke);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _IfinMarkPainter old) =>
      old.leaf != leaf ||
      old.leafDark != leafDark ||
      old.arrow != arrow ||
      old.dot != dot ||
      old.progress != progress;
}

/// Logo yang tumbuh sekali lalu diam. Hanya untuk momen yang jarang: halaman
/// masuk dan daftar yang masih kosong. Tanpa gerak bila pengguna memintanya.
class GrowingMark extends StatelessWidget {
  final double size;
  final bool light;
  const GrowingMark({
    super.key,
    this.size = 72,
    this.light = false,
  });

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
          tween: Tween(begin: AppMotion.reduced(context) ? 1 : 0, end: 1),
          duration: AppMotion.grow,
          builder: (context, value, _) => RepaintBoundary(
              child: IfinMark(
                  size: size,
                  progress: value,
                  leafColor: light ? AppColors.green300 : null))));
}

/// Logo + wordmark horizontal (untuk header/login).
class IfinWordmark extends StatelessWidget {
  final double markSize;
  final String title;
  final bool light;
  // true = teks putih (di atas gradient gelap)

  const IfinWordmark(
      {super.key,
      this.markSize = 42,
      this.title = 'iFintrack',
      this.light = false});

  @override
  Widget build(BuildContext context) {
    final textColor =
        light ? Colors.white : Theme.of(context).colorScheme.onSurface;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GrowingMark(size: markSize, light: light),
        const SizedBox(width: AppSpace.md),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontFamily: AppTypography.family,
                      fontSize: markSize * 0.42,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                      color: textColor)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Paints across the card's actual bounds; no bitmap decode or network fetch.
class BalanceBackdrop extends CustomPainter {
  const BalanceBackdrop();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18
      ..color = AppColors.green300.withValues(alpha: .12);
    canvas.drawCircle(Offset(w * .88, h * .23), h * .46, ring);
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
          dimension: 40,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color.withValues(alpha: dark ? .2 : .1),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Center(child: Icon(icon, size: 20, color: foreground)),
          )),
    );
  }
}
