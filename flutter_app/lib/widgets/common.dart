/// Komponen bersama mengikuti token warna, jarak, dan radius iFintrack.
library;

import 'dart:convert' show JsonEncoder;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;

import '../service/diagnostics.dart';
import '../service/access_store.dart';

import '../service/api_error.dart';
import '../service/session_store.dart';
import '../theme.dart';
import 'brand.dart' show BalanceBackdrop;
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
  final double minWidth;
  const AdaptiveTiles({super.key, required this.children, this.minWidth = 140});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final columns = (box.maxWidth / (minWidth * scale.clamp(1, 2)))
            .floor()
            .clamp(1, children.length);
        final width = (box.maxWidth - 10 * (columns - 1)) / columns;
        return Wrap(spacing: 10, runSpacing: 10, children: [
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

class CashDirectionSelector extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const CashDirectionSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    Widget option(int direction, String label, Color color) {
      final selected = value == direction;
      final scheme = Theme.of(context).colorScheme;
      return Semantics(
        selected: selected,
        inMutuallyExclusiveGroup: true,
        child: TextButton(
          onPressed: () => onChanged(direction),
          style: TextButton.styleFrom(
            foregroundColor: selected ? Colors.white : scheme.onSurface,
            backgroundColor: selected ? color : scheme.surfaceContainerHighest,
            padding: const EdgeInsets.all(AppSpace.sm),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            animationDuration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : kThemeChangeDuration,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (selected) ...[
                const Icon(Icons.check_rounded, size: AppSpace.lg),
                const SizedBox(width: AppSpace.xs),
              ],
              Flexible(child: Text(label, textAlign: TextAlign.center)),
            ],
          ),
        ),
      );
    }

    return AdaptiveTiles(
      children: [
        option(1, 'Pemasukan', AppColors.income),
        option(2, 'Pengeluaran', AppColors.expense),
      ],
    );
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
  final Widget? trailing;
  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        if (trailing != null) trailing!,
        if (actionLabel != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(48, 48),
              tapTargetSize: MaterialTapTargetSize.padded,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(actionLabel!, style: const TextStyle(fontSize: 12.5)),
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

/// Kartu isi dengan border; elevasi dicadangkan untuk hero dan dialog.
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Gradient? gradient;
  final VoidCallback? onTap;
  final Border? border;
  final double radius;
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.lg),
    this.color,
    this.gradient,
    this.onTap,
    this.border,
    this.radius = AppRadius.lg,
  });

  @override
  Widget build(BuildContext context) {
    final dark = isDarkMode(context);
    final decoration = BoxDecoration(
      color: gradient == null
          ? (color ?? Theme.of(context).cardTheme.color)
          : null,
      gradient: gradient,
      borderRadius: BorderRadius.circular(radius),
      border: border ??
          Border.all(
            color: dark
                ? AppColors.lineDark.withValues(alpha: 0.8)
                : AppColors.lineLight.withValues(alpha: 0.9),
          ),
    );
    final content = Padding(
      padding: padding,
      child: SizedBox(width: double.infinity, child: child),
    );
    return Material(
      type: MaterialType.transparency,
      child: Ink(
        decoration: decoration,
        child: onTap == null
            ? content
            : InkWell(
                borderRadius: BorderRadius.circular(radius),
                onTap: onTap,
                child: content,
              ),
      ),
    );
  }
}

/// Kartu hero dengan gradient brand (dipakai dashboard & login).
class HeroCard extends StatelessWidget {
  final Widget child;
  final Gradient? gradient;
  final EdgeInsetsGeometry padding;
  const HeroCard({
    super.key,
    required this.child,
    this.gradient,
    this.padding = const EdgeInsets.all(AppSpace.xl),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: gradient ??
            (isDarkMode(context) ? kHeroDarkGradient : kBrandGradient),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border:
            isDarkMode(context) ? Border.all(color: AppColors.lineDark) : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          child: Stack(children: [
            const Positioned.fill(
                child: RepaintBoundary(
                    child: CustomPaint(painter: BalanceBackdrop()))),
            Padding(
                padding: padding,
                child: SizedBox(width: double.infinity, child: child)),
          ])),
    );
  }
}

/// Nama ToneBadge menghindari bentrok dengan Badge bawaan Material.
class ToneBadge extends StatelessWidget {
  final String text;
  final String tone;
  final IconData? icon;
  final bool solid;
  const ToneBadge(this.text,
      {super.key, this.tone = 'muted', this.icon, this.solid = false});

  @override
  Widget build(BuildContext context) {
    final color = toneColor(context, tone);
    final background = solid
        ? color
        : Color.alphaBlend(
            toneSoft(context, tone), Theme.of(context).cardTheme.color!);
    final foreground = readableTextColor(context, solid ? Colors.white : color,
        background: background);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: solid ? null : Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[
          Icon(icon, size: 11, color: foreground),
          const SizedBox(width: 4),
        ],
        Text(
          text,
          style: TextStyle(
            fontFamily: AppTypography.family,
            fontSize: 10.5,
            height: 1.3,
            fontWeight: FontWeight.w600,
            color: foreground,
          ),
        ),
      ]),
    );
  }
}

class DirectionBadge extends StatelessWidget {
  final Object? value;
  final bool compact;
  const DirectionBadge({super.key, this.value, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final n = toNum(value);
    final isIncome = n == 1;
    final tone = isIncome ? 'success' : (n == 2 ? 'danger' : 'muted');
    final label = isIncome ? 'Masuk' : (n == 2 ? 'Keluar' : '${value ?? '-'}');
    return ToneBadge(
      label,
      tone: tone,
      icon: isIncome
          ? Icons.south_west_rounded
          : (n == 2 ? Icons.north_east_rounded : null),
    );
  }
}

class CategoryChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color? color;
  final bool selected;
  final VoidCallback? onTap;
  const CategoryChip({
    super.key,
    required this.label,
    this.icon = Icons.category_outlined,
    this.color,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.chipFor(label);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: SizedBox(
        width: 66,
        child: Column(children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: selected
                  ? c
                  : c.withValues(alpha: isDarkMode(context) ? 0.22 : 0.13),
              borderRadius: BorderRadius.circular(16),
              border: selected ? Border.all(color: c, width: 1.6) : null,
            ),
            child: Icon(icon,
                size: 22,
                color: selected
                    ? readableTextColor(context, Colors.white, background: c)
                    : c),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: selected ? readableTextColor(context, c) : null,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
          ),
        ]),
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

class EmptyState extends StatelessWidget {
  final String text;
  final String? hint;
  final IconData icon;
  final Widget? action;
  const EmptyState({
    super.key,
    required this.text,
    this.hint,
    this.icon = Icons.inbox_rounded,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12),
      child: Column(children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: muted.withValues(alpha: 0.10),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 26, color: muted),
        ),
        const SizedBox(height: 12),
        Text(
          text,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        if (hint != null) ...[
          const SizedBox(height: 5),
          Text(
            hint!,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (action != null) ...[const SizedBox(height: 14), action!],
      ]),
    );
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
    if (loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 34),
        child: Center(
          child: Column(children: [
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
            const SizedBox(height: 12),
            Text(text, style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
      );
    }
    if (error != null)
      return ErrorBlock(error: error, onRetry: onRetry, hint: errorHint);
    return child;
  }
}

class KvList extends StatelessWidget {
  final List<(String, Object?)> pairs;
  final bool dense;
  const KvList({super.key, required this.pairs, this.dense = false});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: AccessStore.instance,
      builder: (context, _) => _buildAuthorized(context));

  Widget _buildAuthorized(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final visible = pairs
        .where((pair) =>
            !isDiagnosticLabel(pair.$1) && !isInternalIdentifier(pair.$1))
        .toList();
    return Column(
      children: [
        for (var i = 0; i < visible.length; i++) ...[
          if (i > 0)
            Divider(
              height: dense ? 14 : 20,
              color: Theme.of(context).dividerColor.withValues(alpha: 0.6),
            ),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 128,
              child: Text(visible[i].$1,
                  style: Theme.of(context).textTheme.bodySmall),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SelectableText(
                visible[i].$2 == null || '${visible[i].$2}'.isEmpty
                    ? 'Belum ada'
                    : '${visible[i].$2}',
                style: TextStyle(
                  fontFamily: AppTypography.family,
                  fontSize: 12.5,
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                  color: muted,
                ),
              ),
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
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                ),
          ),
        ]),
        const SizedBox(height: 6),
        JsonViewer(value: value),
      ],
    );
  }
}

class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final String tone;
  final IconData? icon;
  final String? delta;
  final bool deltaPositive;
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    this.tone = '',
    this.icon,
    this.delta,
    this.deltaPositive = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = tone.isEmpty
        ? Theme.of(context).colorScheme.onSurface
        : toneColor(context, tone);
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.labelMedium),
          ),
          if (icon != null)
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: c.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 14, color: c),
            ),
        ]),
        const SizedBox(height: 8),
        Text(
          value,
          style: TextStyle(
            fontFamily: AppTypography.family,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            color: c,
          ),
        ),
        if (delta != null) ...[
          const SizedBox(height: 4),
          Row(children: [
            Icon(
              deltaPositive
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              size: 12,
              color: deltaPositive ? AppColors.income : AppColors.expense,
            ),
            const SizedBox(width: 2),
            Flexible(
                child: Text(
              delta!,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
                color: toneColor(context, deltaPositive ? 'income' : 'expense'),
              ),
            )),
          ]),
        ],
      ]),
    );
  }
}

class TransactionTile extends StatelessWidget {
  final Map<String, dynamic> row;
  final VoidCallback? onTap;
  final bool showDate;
  const TransactionTile(
      {super.key, required this.row, this.onTap, this.showDate = true});

  @override
  Widget build(BuildContext context) {
    final jenis = toNum(row['jenis']);
    final isIncome = jenis == 1;
    final name = '${row['name'] ?? '-'}';
    final hasCategory =
        row['category'] is Map && row['category']['category_name'] != null;
    final cat =
        hasCategory ? '${row['category']['category_name']}' : 'Tanpa kategori';
    final nominal = toNum(row['nominal']) ?? 0;
    final color = toneColor(context, isIncome ? 'income' : 'expense');
    // Tanpa kategori, warna arah menggantikan warna kategori yang tidak tersedia.
    final chipColor = color;

    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 3),
        Text(
            showDate && row['transactionDate'] != null
                ? '$cat · ${fmtDateTime(row['transactionDate'])}'
                : cat,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall),
      ],
    );
    final amountText =
        '${isIncome ? '+' : '−'}${fmtMoney(nominal.abs(), wrap: true)}';
    final amount = Text(amountText,
        style: TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()]));

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: chipColor.withValues(
                  alpha: isDarkMode(context) ? 0.24 : 0.14),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              categoryIcon(cat, income: isIncome),
              size: 19,
              color: chipColor,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(child: LayoutBuilder(builder: (context, box) {
            final amountMeasure = TextPainter(
                text: TextSpan(
                    text: amountText,
                    style: const TextStyle(
                        fontFamily: AppTypography.family,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700)),
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context))
              ..layout();
            final inline = box.maxWidth >= 220 &&
                amountMeasure.width <= box.maxWidth * .48;
            amountMeasure.dispose();
            if (inline) {
              return Row(children: [
                Expanded(child: heading),
                const SizedBox(width: 12),
                Flexible(child: amount)
              ]);
            }
            return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [heading, const SizedBox(height: 6), amount]);
          })),
        ]),
      ),
    );
  }
}

class FilterChips extends StatelessWidget {
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelected;
  final Map<String, String>? labels;
  const FilterChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.labels,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (final o in options)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(labels?[o] ?? o),
              selected: selected == o,
              onSelected: (_) => onSelected(o),
              showCheckmark: false,
              backgroundColor: Colors.transparent,
              selectedColor: primary,
              labelStyle: TextStyle(
                fontFamily: AppTypography.family,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: selected == o
                    ? Theme.of(context).colorScheme.onPrimary
                    : null,
              ),
              side: BorderSide(
                color: selected == o ? primary : Theme.of(context).dividerColor,
              ),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.pill)),
            ),
          ),
      ]),
    );
  }
}

class InfoTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  const InfoTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.color = AppColors.green700,
  });

  @override
  Widget build(BuildContext context) {
    final background = Color.alphaBlend(
        color.withValues(alpha: isDarkMode(context) ? 0.16 : 0.10),
        Theme.of(context).cardTheme.color!);
    final foreground =
        readableTextColor(context, color, background: background);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(children: [
        Icon(icon, size: 18, color: foreground),
        const SizedBox(width: 9),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: readableTextColor(
                        context, Theme.of(context).colorScheme.onSurfaceVariant,
                        background: background))),
            const SizedBox(height: 1),
            Text(
              value,
              style: TextStyle(
                fontFamily: AppTypography.family,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: foreground,
              ),
            ),
          ]),
        ),
      ]),
    );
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
      builder: (context) => AlertDialog(
              title: Text(title),
              content: Text(message),
              actions: [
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
