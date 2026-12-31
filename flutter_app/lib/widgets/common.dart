/// Komponen bersama mengikuti token warna, jarak, dan radius iFintrack.
library;

import 'dart:convert' show JsonEncoder;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show HapticFeedback, LengthLimitingTextInputFormatter;

import '../service/diagnostics.dart';
import '../service/access_store.dart';

import '../service/api_error.dart';
import '../service/session_store.dart';
import '../theme.dart';
import 'brand.dart' show BalanceBackdrop, GrowingMark, MenuIcon;
import 'category_selector.dart' show categoryIcon;
import '../util/columnar.dart' show toNum;
import '../util/format.dart';
import '../util/list_page.dart' show maxSearchLength;

const jsonPretty = JsonEncoder.withIndent('  ');

/// Lebar maksimum konten. Di ponsel tidak berpengaruh; di tablet/BlueStacks
/// (layar lebar) konten tetap terbaca alih-alih melar mengikuti layar.
const double kContentMaxWidth = 720;

/// Lives for the signed-in home shell, across refreshes and pocket switches.
class BalancePrivacy extends InheritedNotifier<ValueNotifier<bool>> {
  const BalancePrivacy({
    super.key,
    required super.notifier,
    required super.child,
  });

  static bool hidden(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<BalancePrivacy>()
          ?.notifier
          ?.value ??
      false;

  static void toggle(BuildContext context) {
    final state =
        context.getInheritedWidgetOfExactType<BalancePrivacy>()!.notifier!;
    state.value = !state.value;
  }
}

class BalanceToggle extends StatelessWidget {
  const BalanceToggle({super.key});
  @override
  Widget build(BuildContext context) {
    final hidden = BalancePrivacy.hidden(context);
    return IconButton(
      tooltip: hidden ? 'Tampilkan saldo' : 'Sembunyikan saldo',
      onPressed: () => BalancePrivacy.toggle(context),
      style: IconButton.styleFrom(
        foregroundColor: isDarkMode(context) ? AppColors.amber : Colors.white,
        backgroundColor: Colors.white.withValues(alpha: .07),
      ),
      icon: Icon(
        hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        size: AppSpace.xl,
      ),
    );
  }
}

/// Content-driven tiles wrap at narrow widths and at large accessibility text.
class AdaptiveTiles extends StatelessWidget {
  final List<Widget> children;
  final double minWidth, gap;
  const AdaptiveTiles(
      {super.key,
      required this.children,
      this.minWidth = 140,
      this.gap = AppSpace.md});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final columns = (box.maxWidth / (minWidth * scale.clamp(1, 2)))
            .floor()
            .clamp(1, children.length);
        final width = (box.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final child in children) SizedBox(width: width, child: child)
        ]);
      });
}

/// Membungkus isi layar agar tidak melebar di perangkat layar besar.
class ContentWidth extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const ContentWidth(
      {super.key, required this.child, this.maxWidth = kContentMaxWidth});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

class ListSearchField extends StatefulWidget {
  final String label;
  final String hint;
  final ValueChanged<String> onChanged;
  const ListSearchField({
    super.key,
    required this.label,
    required this.hint,
    required this.onChanged,
  });

  @override
  State<ListSearchField> createState() => _ListSearchFieldState();
}

class _ListSearchFieldState extends State<ListSearchField> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _controller,
        textInputAction: TextInputAction.search,
        inputFormatters: [LengthLimitingTextInputFormatter(maxSearchLength)],
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: widget.hint,
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: _controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Hapus pencarian',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () {
                    _controller.clear();
                    widget.onChanged('');
                  },
                ),
        ),
        onChanged: widget.onChanged,
      );
}

/// Dua pilihan arah kas. Warna menandai arah lewat teks dan ikon saja, jadi
/// mencatat pengeluaran biasa tidak terlihat seperti peringatan.
class CashDirectionSelector extends StatelessWidget {
  final int value;
  final ValueChanged<int>? onChanged;
  const CashDirectionSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget option(int direction, String label, String tone, IconData icon) {
      final selected = value == direction;
      final ink = selected
          ? toneColor(context, tone)
          : theme.colorScheme.onSurfaceVariant;
      return Semantics(
        selected: selected,
        inMutuallyExclusiveGroup: true,
        child: TextButton(
          onPressed: onChanged == null
              ? null
              : () {
                  if (!selected) HapticFeedback.selectionClick();
                  onChanged!(direction);
                },
          style: TextButton.styleFrom(
              foregroundColor: ink,
              disabledForegroundColor: ink,
              backgroundColor:
                  selected ? theme.cardTheme.color : Colors.transparent,
              disabledBackgroundColor:
                  selected ? theme.cardTheme.color : Colors.transparent,
              padding: const EdgeInsets.all(AppSpace.sm),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  side: selected
                      ? BorderSide(color: theme.dividerColor)
                      : BorderSide.none),
              animationDuration:
                  AppMotion.reduced(context) ? Duration.zero : AppMotion.quick),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: AppSpace.lg),
              const SizedBox(width: AppSpace.sm),
              Flexible(child: Text(label, textAlign: TextAlign.center)),
            ],
          ),
        ),
      );
    }

    return DecoratedBox(
        decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(AppRadius.md)),
        child: Padding(
            padding: const EdgeInsets.all(AppSpace.xs),
            child: AdaptiveTiles(
              gap: AppSpace.xs,
              children: [
                option(1, 'Pemasukan', 'income', Icons.south_west_rounded),
                option(2, 'Pengeluaran', 'expense', Icons.north_east_rounded),
              ],
            )));
  }
}

class PageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget? leading;
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.leading,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.lg),
        child: LayoutBuilder(builder: (context, box) {
          final heading =
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title, style: Theme.of(context).textTheme.headlineSmall),
                  if (subtitle?.isNotEmpty == true) ...[
                    const SizedBox(height: 3),
                    Text(subtitle!,
                        style: Theme.of(context).textTheme.bodySmall)
                  ],
                ])),
          ]);
          if (actions.isNotEmpty &&
              box.maxWidth >= 340 &&
              MediaQuery.textScalerOf(context).scale(1) <= 1.3) {
            return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(child: heading),
                  const SizedBox(width: 12),
                  Wrap(spacing: 8, children: actions),
                ]);
          }
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                heading,
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: actions)
                ],
              ]);
        }),
      );
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  const SectionHeader(
      {super.key, required this.title, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        if (actionLabel != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(48, 48),
              tapTargetSize: MaterialTapTargetSize.padded,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(actionLabel!),
              const SizedBox(width: 2),
              const Icon(Icons.chevron_right_rounded, size: 16),
            ]),
          ),
      ],
    );
  }
}

class Panel extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final List<Widget> children;
  final EdgeInsetsGeometry? padding;
  final Widget? child;
  const Panel({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.children = const [],
    this.padding,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.lg),
      child: AppCard(
        padding: padding ?? const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: Theme.of(context).textTheme.bodySmall)
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: actions)
              ],
            ]),
            const SizedBox(height: AppSpace.md),
            if (child != null) child! else ...children,
          ],
        ),
      ),
    );
  }
}

void showSnack(BuildContext context, String message, {bool error = false}) {
  if (!context.mounted) return;
  final scheme = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(safeErrorText(message),
          style: error ? TextStyle(color: scheme.onError) : null),
      backgroundColor: error ? scheme.error : null));
}

/// Jarak tepi yang sama untuk semua layar daftar.
const kScreenPadding =
    EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.sm, AppSpace.lg, AppSpace.xxl);

/// Kartu isi dengan border; elevasi dicadangkan untuk hero dan dialog.
/// Kartu yang bisa diketuk mengecil sedikit saat ditekan.
class AppCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final VoidCallback? onTap;
  final double radius;
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.lg),
    this.color,
    this.onTap,
    this.radius = AppRadius.lg,
  });

  @override
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = Padding(
        padding: widget.padding,
        child: SizedBox(width: double.infinity, child: widget.child));
    final card = Material(
        color: widget.color ?? theme.cardTheme.color,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(widget.radius),
            side: BorderSide(color: theme.dividerColor)),
        clipBehavior: Clip.antiAlias,
        child: widget.onTap == null
            ? content
            : InkWell(
                onTap: widget.onTap,
                onHighlightChanged: (value) => setState(() => _pressed = value),
                child: content));
    if (widget.onTap == null) return card;
    return AnimatedScale(
        scale: _pressed && !AppMotion.reduced(context) ? .98 : 1,
        duration: AppMotion.press,
        curve: AppMotion.easeOut,
        child: card);
  }
}

/// Satu kartu berisi baris sejenis, dipisah garis tipis.
class RowGroup extends StatelessWidget {
  final List<Widget> children;
  const RowGroup({super.key, required this.children});
  @override
  Widget build(BuildContext context) => AppCard(
        padding: EdgeInsets.zero,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0)
              const Divider(indent: AppSpace.lg, endIndent: AppSpace.lg),
            child
          ]
        ]),
      );
}

/// Baris daftar: penanda, judul, keterangan, lalu nilai di tepi kanan.
/// Saat teks diperbesar, nilainya turun ke bawah judul.
class AppRow extends StatelessWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;

  /// Penanda singkat di samping judul, misalnya "Anda".
  final Widget? badge;
  final String? value;
  final String? valueSemantics;
  final Color? valueColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Widget? below;
  final int subtitleLines;
  const AppRow(
      {super.key,
      required this.title,
      this.leading,
      this.subtitle,
      this.badge,
      this.value,
      this.valueSemantics,
      this.valueColor,
      this.trailing,
      this.onTap,
      this.below,
      this.subtitleLines = 2});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final heading =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(
            child: Text(title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.titleSmall)),
        if (badge != null) ...[const SizedBox(width: AppSpace.sm), badge!]
      ]),
      if (subtitle?.isNotEmpty == true)
        Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(subtitle!,
                maxLines: subtitleLines,
                overflow: TextOverflow.ellipsis,
                style: text.bodySmall))
    ]);
    final valueStyle = text.titleSmall!.copyWith(
        fontWeight: FontWeight.w700,
        color: valueColor,
        fontFeatures: const [FontFeature.tabularFigures()]);
    final amount = value == null
        ? null
        : Text(value!,
            semanticsLabel: valueSemantics,
            textAlign: TextAlign.end,
            style: valueStyle);
    return InkWell(
        onTap: onTap,
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
                padding: EdgeInsetsDirectional.only(
                    start: AppSpace.lg,
                    end: trailing == null ? AppSpace.lg : AppSpace.xs,
                    top: AppSpace.md,
                    bottom: AppSpace.md),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          if (leading != null) ...[
                            leading!,
                            const SizedBox(width: AppSpace.md)
                          ],
                          Expanded(
                            child: amount == null
                                ? heading
                                : LayoutBuilder(builder: (context, box) {
                                    final measure = TextPainter(
                                        text: TextSpan(
                                            text: value, style: valueStyle),
                                        textDirection:
                                            Directionality.of(context),
                                        textScaler:
                                            MediaQuery.textScalerOf(context))
                                      ..layout();
                                    final width = measure.width;
                                    measure.dispose();
                                    if (box.maxWidth >= 200 &&
                                        width <= box.maxWidth * .55) {
                                      return Row(children: [
                                        Expanded(child: heading),
                                        const SizedBox(width: AppSpace.md),
                                        amount
                                      ]);
                                    }
                                    return Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          heading,
                                          const SizedBox(height: AppSpace.xs),
                                          amount
                                        ]);
                                  }),
                          ),
                          if (trailing != null) trailing!
                        ],
                      ),
                      if (below != null) ...[
                        const SizedBox(height: AppSpace.sm),
                        below!
                      ]
                    ]))));
  }
}

/// Batang proporsi 0..1, misalnya porsi kategori terhadap total.
class ShareBar extends StatelessWidget {
  final double share;
  final Color color;
  const ShareBar({super.key, required this.share, required this.color});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
          child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: SizedBox(
            height: AppSpace.xs,
            child: Stack(fit: StackFit.expand, children: [
              ColoredBox(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest),
              FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: share.clamp(0, 1).toDouble(),
                  child: ColoredBox(color: color)),
            ])),
      ));
}

/// Nama kategori, nilainya, dan porsinya. Dipakai laporan dan beranda.
class CategoryShareRow extends StatelessWidget {
  final String name, value;
  final num share;
  final Color color;
  final VoidCallback? onTap;
  const CategoryShareRow(
      {super.key,
      required this.name,
      required this.value,
      required this.share,
      required this.color,
      this.onTap});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: onTap == null ? 0 : 48),
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
                child: Column(children: [
                  Row(children: [
                    Expanded(child: Text(name, style: text.bodyMedium)),
                    const SizedBox(width: AppSpace.md),
                    Text(value,
                        style: text.labelLarge?.copyWith(fontFeatures: const [
                          FontFeature.tabularFigures(),
                        ]))
                  ]),
                  const SizedBox(height: AppSpace.sm),
                  ShareBar(share: share.toDouble(), color: color)
                ]))));
  }
}

/// Pemasukan, pengeluaran, dan selisihnya dalam satu kartu tanpa kotak di
/// dalam kotak.
class CashFlowCard extends StatelessWidget {
  final num income, expense;
  final String caption;
  final bool showNet;
  const CashFlowCard(
      {super.key,
      required this.income,
      required this.expense,
      required this.caption,
      this.showNet = false});

  @override
  Widget build(BuildContext context) {
    final net = income - expense;
    final text = Theme.of(context).textTheme;
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(caption, style: text.bodySmall),
        const SizedBox(height: AppSpace.md),
        CashFlowFigures(income: income, expense: expense),
        if (showNet) ...[
          const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpace.md),
              child: Divider()),
          Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpace.md,
              runSpacing: AppSpace.xs,
              children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('Selisih', style: text.bodyMedium),
                  const SizedBox(width: AppSpace.sm),
                  if (net == 0)
                    const ToneBadge('Seimbang', tone: 'info')
                  else
                    ToneBadge(net > 0 ? 'Surplus' : 'Defisit',
                        tone: net > 0 ? 'income' : 'expense')
                ]),
                Text(
                  fmtMoney(net, wrap: true),
                  style: text.titleMedium?.copyWith(fontFeatures: const [
                    FontFeature.tabularFigures(),
                  ]),
                )
              ])
        ]
      ]),
    );
  }
}

/// Dua angka arus kas berdampingan; [onHero] untuk latar hijau atau navy.
class CashFlowFigures extends StatelessWidget {
  final num income, expense;
  final bool onHero;
  const CashFlowFigures(
      {super.key,
      required this.income,
      required this.expense,
      this.onHero = false});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget figure(String label, num value, String tone, IconData icon) {
      final accent = onHero ? AppColors.heroMuted : toneColor(context, tone);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: AppSpace.lg, color: accent),
          const SizedBox(width: AppSpace.xs),
          Flexible(
              child: Text(label,
                  style: text.bodySmall
                      ?.copyWith(color: onHero ? AppColors.heroMuted : null)))
        ]),
        const SizedBox(height: 2),
        FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(fmtMoney(value),
                style: text.titleMedium?.copyWith(
                    color: onHero ? Colors.white : null,
                    fontFeatures: const [FontFeature.tabularFigures()])))
      ]);
    }

    return AdaptiveTiles(minWidth: 125, children: [
      figure('Pemasukan', income, 'income', Icons.south_west_rounded),
      figure('Pengeluaran', expense, 'expense', Icons.north_east_rounded),
    ]);
  }
}

/// Kartu hero dengan gradient brand (dipakai dashboard & login).
class HeroCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const HeroCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(AppSpace.xl)});

  @override
  Widget build(BuildContext context) {
    return Container(
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: isDarkMode(context) ? kHeroDarkGradient : kBrandGradient,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: isDarkMode(context)
              ? Border.all(color: AppColors.lineDark)
              : null,
        ),
        child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            child: Stack(children: [
              const Positioned.fill(
                child: RepaintBoundary(
                    child: CustomPaint(painter: BalanceBackdrop())),
              ),
              Padding(
                  padding: padding,
                  child: SizedBox(width: double.infinity, child: child))
            ])));
  }
}

/// Nama ToneBadge menghindari bentrok dengan Badge bawaan Material.
class ToneBadge extends StatelessWidget {
  final String text;
  final String tone;
  const ToneBadge(this.text, {super.key, this.tone = 'muted'});

  @override
  Widget build(BuildContext context) {
    final background = Color.alphaBlend(
        toneSoft(context, tone), Theme.of(context).cardTheme.color!);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: 2),
      decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppRadius.pill)),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: readableTextColor(context, toneColor(context, tone),
                  background: background),
            ),
      ),
    );
  }
}

class Callout extends StatelessWidget {
  final String tone;
  final String text;
  final IconData? icon;
  const Callout({super.key, required this.tone, required this.text, this.icon});

  IconData get _icon {
    if (icon != null) return icon!;
    switch (tone) {
      case 'success':
        return Icons.check_circle_outline_rounded;
      case 'error':
      case 'danger':
        return Icons.error_outline_rounded;
      case 'warn':
        return Icons.warning_amber_rounded;
      default:
        return Icons.info_outline_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = toneColor(context, tone == 'error' ? 'danger' : tone);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: toneSoft(context, tone == 'error' ? 'danger' : tone),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(_icon, size: 16, color: color),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            '${visibleDiagnosticValue(text)}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: isDarkMode(context)
                      ? AppColors.textDark
                      : AppColors.textLight,
                  height: 1.45,
                ),
          ),
        ),
      ]),
    );
  }
}

/// Daftar kosong. Tanpa [icon], logo yang tumbuh menyambut data pertama;
/// dengan [icon], misalnya hasil pencarian nihil, cukup penanda tenang.
class EmptyState extends StatelessWidget {
  final String text;
  final String? hint;
  final IconData? icon;
  final Widget? action;
  const EmptyState({
    super.key,
    required this.text,
    this.hint,
    this.icon,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
        padding: const EdgeInsets.symmetric(
            vertical: AppSpace.xxl, horizontal: AppSpace.md),
        child: SizedBox(
          width: double.infinity,
          child: Column(children: [
            if (icon == null)
              const GrowingMark()
            else
              Icon(icon, size: 32, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: AppSpace.md),
            Text(text,
                textAlign: TextAlign.center, style: theme.textTheme.titleSmall),
            if (hint != null) ...[
              const SizedBox(height: AppSpace.xs),
              Text(
                hint!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: AppSpace.lg),
              action!
            ],
          ]),
        ));
  }
}

class ErrorBlock extends StatelessWidget {
  final Object? error;
  final VoidCallback? onRetry;
  final String? hint;
  const ErrorBlock({super.key, this.error, this.onRetry, this.hint});

  @override
  Widget build(BuildContext context) {
    final Object? err = error;
    final message = safeErrorText(err is ApiError ? err.message : err);
    final serverHint = err is ApiError ? err.hint : null;
    // Petunjuk dari backend sering menjelaskan pesan yang sama; tampilkan
    // sekali saja agar tidak ada dua blok kuning identik.
    final showServerHint =
        serverHint != null && serverHint.trim() != message.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(children: [
        Callout(tone: 'error', text: message),
        if (diagnosticsAllowed && showServerHint)
          Callout(tone: 'warn', text: serverHint),
        if (diagnosticsAllowed &&
            hint != null &&
            hint != serverHint &&
            hint != message)
          Callout(tone: 'warn', text: hint!),
        if (onRetry != null) ...[
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 17),
            label: const Text('Coba lagi'),
          ),
        ],
      ]),
    );
  }
}

class WithLoading extends StatelessWidget {
  final bool loading;
  final Object? error;
  final VoidCallback? onRetry;
  final String text;
  final String? errorHint;
  final Widget child;
  const WithLoading({
    super.key,
    required this.loading,
    this.error,
    this.onRetry,
    this.text = 'Memuat…',
    this.errorHint,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) return LoadingRows(label: text);
    if (error != null)
      return ErrorBlock(error: error, onRetry: onRetry, hint: errorHint);
    return child;
  }
}

/// Isi layar penuh selama kantong aktif diperiksa.
class ScreenLoading extends StatelessWidget {
  final String text;
  const ScreenLoading({super.key, required this.text});

  @override
  Widget build(BuildContext context) =>
      ListView(padding: kScreenPadding, children: [LoadingRows(label: text)]);
}

/// Bentuk baris yang akan datang, supaya isi tidak melompat saat tiba.
class LoadingRows extends StatefulWidget {
  final String label;
  final int count;
  const LoadingRows({super.key, this.label = 'Memuat…', this.count = 4});

  @override
  State<LoadingRows> createState() => _LoadingRowsState();
}

class _LoadingRowsState extends State<LoadingRows>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900), value: 1);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _pulse
        ..stop()
        ..value = 1;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true, min: .45, max: 1);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    Widget block(double width, double height) => DecoratedBox(
        decoration: BoxDecoration(
            color: color, borderRadius: BorderRadius.circular(AppRadius.sm)),
        child: SizedBox(width: width, height: height));
    return Semantics(
        label: widget.label,
        liveRegion: true,
        child: FadeTransition(
            opacity: _pulse,
            child: RepaintBoundary(
                child: RowGroup(children: [
              for (var i = 0; i < widget.count; i++)
                Padding(
                    padding: const EdgeInsets.all(AppSpace.lg),
                    child: Row(children: [
                      block(40, 40),
                      const SizedBox(width: AppSpace.md),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            FractionallySizedBox(
                              widthFactor: i.isEven ? .7 : .5,
                              child: block(double.infinity, 12),
                            ),
                            const SizedBox(height: AppSpace.sm),
                            FractionallySizedBox(
                                widthFactor: .35,
                                child: block(double.infinity, 10))
                          ]))
                    ]))
            ]))));
  }
}

class KvList extends StatelessWidget {
  final List<(String, Object?)> pairs;
  const KvList({super.key, required this.pairs});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: AccessStore.instance,
      builder: (context, _) => _buildAuthorized(context));

  Widget _buildAuthorized(BuildContext context) {
    final visible = pairs
        .where((pair) =>
            !isDiagnosticLabel(pair.$1) && !isInternalIdentifier(pair.$1))
        .toList();
    return Column(
      children: [
        for (var i = 0; i < visible.length; i++) ...[
          if (i > 0) Divider(height: AppSpace.xl),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                flex: 2,
                child: Text(visible[i].$1,
                    style: Theme.of(context).textTheme.bodySmall)),
            const SizedBox(width: AppSpace.lg),
            Expanded(
              flex: 3,
              child: SelectableText(
                  visible[i].$2 == null || '${visible[i].$2}'.isEmpty
                      ? 'Belum ada'
                      : '${visible[i].$2}',
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.bodyMedium),
            ),
          ]),
        ],
      ],
    );
  }
}

class JsonViewer extends StatelessWidget {
  final Object? value;
  const JsonViewer({super.key, this.value});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: AccessStore.instance,
      builder: (context, _) => _buildAuthorized(context));

  Widget _buildAuthorized(BuildContext context) {
    if (!diagnosticsAllowed) return const SizedBox.shrink();
    String text;
    try {
      text = jsonPretty.convert(visibleDiagnosticValue(value));
    } catch (_) {
      text = 'Rincian belum dapat ditampilkan.';
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
            color: Theme.of(context).dividerColor.withValues(alpha: 0.6)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SelectableText(
          text,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                height: 1.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ),
    );
  }
}

/// Raw JSON memerlukan izin API Logging dan preferensi debug aktif.
class RawJsonSection extends StatelessWidget {
  final Object? value;
  final String label;
  final bool force;
  const RawJsonSection({
    super.key,
    this.value,
    this.label = 'Raw JSON',
    this.force = false,
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: AccessStore.instance,
      builder: (context, _) => _buildAuthorized(context));

  Widget _buildAuthorized(BuildContext context) {
    final session = SessionStore.instance;
    if (!diagnosticsAllowed ||
        (!force && !(session.debugMode && session.showRawJson))) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Row(children: [
          Icon(Icons.data_object_rounded,
              size: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ]),
        const SizedBox(height: 6),
        JsonViewer(value: value),
      ],
    );
  }
}

class TransactionTile extends StatelessWidget {
  final Map<String, dynamic> row;
  final VoidCallback? onTap;

  /// Di bawah judul tanggal, baris cukup menampilkan jamnya.
  final bool showDate;
  const TransactionTile(
      {super.key, required this.row, this.onTap, this.showDate = true});

  @override
  Widget build(BuildContext context) {
    final income = toNum(row['jenis']) == 1;
    final raw = row['category'];
    final transfer = row['transfer'] is Map;
    final category = transfer
        ? 'Antar kantong'
        : raw is Map && raw['category_name'] != null
            ? '${raw['category_name']}'
            : 'Tanpa kategori';
    final date = parseDate(row['transactionDate']);
    final when = date == null
        ? null
        : showDate
            ? fmtDateTime(row['transactionDate'])
            : '${date.hour.toString().padLeft(2, '0')}.${date.minute.toString().padLeft(2, '0')}';
    final color = toneColor(
        context, transfer ? 'primary' : (income ? 'income' : 'expense'));

    return AppRow(
        onTap: onTap,
        leading: MenuIcon(
            icon: transfer
                ? Icons.swap_horiz_rounded
                : categoryIcon(category, income: income),
            color: color),
        title: '${row['name'] ?? '-'}',
        subtitle: when == null ? category : '$category · $when',
        value: '${income ? '+' : '−'}'
            '${fmtMoney((toNum(row['nominal']) ?? 0).abs(), wrap: true)}',
        // Pengeluaran adalah keadaan biasa; hanya pemasukan yang diberi warna.
        valueColor: income && !transfer ? color : null);
  }
}

/// Saringan satu baris yang bisa digeser. [leading] untuk tombol sebarisnya,
/// misalnya pemilih periode.
class FilterChips extends StatelessWidget {
  final Map<String, String> options;
  final String selected;
  final ValueChanged<String> onSelected;
  final Widget? leading;
  const FilterChips(
      {super.key,
      required this.options,
      required this.selected,
      required this.onSelected,
      this.leading});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: AppSpace.sm)
          ],
          for (final option in options.entries)
            Padding(
              padding: const EdgeInsets.only(right: AppSpace.sm),
              child: AppChoice(
                label: option.value,
                selected: selected == option.key,
                onSelected: () => onSelected(option.key),
              ),
            ),
        ]),
      );
}

/// Satu-satunya gaya pil pilihan di aplikasi.
class AppChoice extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onSelected;
  final Widget? avatar;
  const AppChoice(
      {super.key,
      required this.label,
      required this.selected,
      required this.onSelected,
      this.avatar});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ChoiceChip(
        avatar: avatar,
        label: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
        labelStyle: Theme.of(context)
            .textTheme
            .labelMedium
            ?.copyWith(color: selected ? scheme.onPrimary : scheme.onSurface),
        selected: selected,
        onSelected: onSelected == null
            ? null
            : (_) {
                if (!selected) HapticFeedback.selectionClick();
                onSelected!();
              });
  }
}

/// Konfirmasi lalu hapus. Mengembalikan true bila server sudah menghapus;
/// penolakan dijelaskan, dengan [inUse] sebagai alasan untuk HTTP 409.
Future<bool> confirmDelete(BuildContext context,
    {required String title,
    required String message,
    required String inUse,
    required Future<void> Function() delete}) async {
  final messenger = ScaffoldMessenger.of(context);
  final scheme = Theme.of(context).colorScheme;
  final ok = await showDialog<bool>(
      context: context,
      builder: (context) =>
          AlertDialog(title: Text(title), content: Text(message), actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Batal')),
            FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Hapus'))
          ]));
  if (ok != true) return false;
  try {
    await delete();
    return true;
  } on Object catch (e) {
    final reason = switch (e is ApiError ? e.status : 0) {
      409 => inUse,
      404 => 'Data ini sudah tidak ada. Muat ulang daftar.',
      405 => 'Server ini belum mendukung penghapusan.',
      403 || 406 => 'Akun Anda tidak memiliki izin untuk menghapus data ini.',
      _ => safeErrorText(e),
    };
    messenger.clearSnackBars();
    messenger.showSnackBar(SnackBar(
        content: Text(reason, style: TextStyle(color: scheme.onError)),
        backgroundColor: scheme.error));
    return false;
  }
}
