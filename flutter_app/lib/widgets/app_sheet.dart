/// Satu bentuk lembar bawah untuk formulir, rincian, dan pilihan.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import '../service/diagnostics.dart' show safeErrorText;
import '../theme.dart';
import 'common.dart';

Future<T?> showAppSheet<T>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      sheetAnimationStyle: AppMotion.reduced(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: AppMotion.sheet,
              reverseDuration: AppMotion.quick,
              curve: AppMotion.easeSheet,
              reverseCurve: AppMotion.easeSheet,
            ),
      builder: builder,
    );

class AppSheet extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String closeTooltip;

  /// Isi yang menggulir sendiri dipasang lewat [body], selain itu [child].
  final Widget? child, body;

  /// Tombol yang tetap terlihat di bawah isi yang menggulir.
  final Widget? footer;
  final bool closable;
  const AppSheet({
    super.key,
    required this.title,
    this.subtitle,
    this.closeTooltip = 'Tutup',
    this.child,
    this.body,
    this.footer,
    this.closable = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final available = MediaQuery.sizeOf(context).height - keyboard;
    // Layar pendek dan teks besar: judul mengalah pada isinya.
    final compact = available < 320 ||
        (available < 440 && MediaQuery.textScalerOf(context).scale(1) > 1.3);
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Material(
        color: theme.cardTheme.color,
        clipBehavior: Clip.antiAlias,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.xl),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: available * .92,
            maxWidth: kContentMaxWidth,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!compact) ...[
                  const SizedBox(height: AppSpace.sm),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.dividerColor,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: const SizedBox(width: 40, height: AppSpace.xs),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.xl,
                      AppSpace.xs,
                      AppSpace.sm,
                      AppSpace.xs,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: theme.textTheme.titleLarge),
                              if (subtitle != null)
                                Text(
                                  subtitle!,
                                  style: theme.textTheme.bodySmall,
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: closeTooltip,
                          onPressed:
                              closable ? () => Navigator.pop(context) : null,
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                ],
                Flexible(
                  child: body ??
                      SingleChildScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(
                          AppSpace.xl,
                          AppSpace.sm,
                          AppSpace.xl,
                          AppSpace.xl,
                        ),
                        child: SizedBox(width: double.infinity, child: child),
                      ),
                ),
                if (footer != null) ...[
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.xl,
                      AppSpace.md,
                      AppSpace.xl,
                      AppSpace.md,
                    ),
                    child: SizedBox(width: double.infinity, child: footer),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tombol simpan yang selalu terlihat, dengan pesan gagal tepat di atasnya.
class SubmitFooter extends StatelessWidget {
  final String label;
  final bool busy;
  final Object? error;
  final VoidCallback? onPressed;
  const SubmitFooter({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
    this.error,
  });

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null)
            Semantics(
              liveRegion: true,
              child: Callout(tone: 'error', text: safeErrorText(error)),
            ),
          FilledButton(
            onPressed: busy ? null : onPressed,
            child: busy
                ? SizedBox.square(
                    dimension: AppSpace.xl,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      semanticsLabel: 'Menyimpan',
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  )
                : Text(label),
          ),
        ],
      );
}

/// Formulir pendek. Tetap terbuka bila [onSubmit] gagal, sehingga isian tidak
/// hilang; mengembalikan true setelah berhasil.
Future<bool> showFormSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  String? note,
  required String submitLabel,
  required List<Widget> children,
  required Future<bool> Function() onSubmit,
}) async =>
    await showAppSheet<bool>(
      context,
      (_) => _FormSheet(
        title: title,
        subtitle: subtitle,
        note: note,
        submitLabel: submitLabel,
        onSubmit: onSubmit,
        children: children,
      ),
    ) ??
    false;

class _FormSheet extends StatefulWidget {
  final String title, submitLabel;
  final String? subtitle, note;
  final List<Widget> children;
  final Future<bool> Function() onSubmit;
  const _FormSheet({
    required this.title,
    required this.submitLabel,
    required this.children,
    required this.onSubmit,
    this.subtitle,
    this.note,
  });

  @override
  State<_FormSheet> createState() => _FormSheetState();
}

class _FormSheetState extends State<_FormSheet> {
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  Object? _error;

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final done = await widget.onSubmit();
      if (!mounted) return;
      if (done) {
        HapticFeedback.lightImpact();
        Navigator.pop(context, true);
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: AppSheet(
          title: widget.title,
          subtitle: widget.subtitle,
          closable: !_busy,
          footer: SubmitFooter(
            label: widget.submitLabel,
            busy: _busy,
            error: _error,
            onPressed: _submit,
          ),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.note != null) ...[
                  Callout(tone: 'info', text: widget.note!),
                  const SizedBox(height: AppSpace.sm),
                ],
                for (final (i, field) in widget.children.indexed) ...[
                  if (i > 0) const SizedBox(height: AppSpace.md),
                  field,
                ],
              ],
            ),
          ),
        ),
      );
}

/// Isian wajib dengan pesan [required] bila kosong.
String? Function(String?) requiredField(String required) =>
    (value) => value == null || value.trim().isEmpty ? required : null;

/// Kata sandi dengan tombol lihat. [isNew] menerapkan batas minimal server.
class PasswordField extends StatefulWidget {
  static const minLength = 12;
  final TextEditingController controller;
  final String label;
  final bool isNew;
  final String? Function(String value)? validator;
  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.isNew = false,
    this.validator,
  });

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: widget.controller,
        obscureText: !_visible,
        enableSuggestions: false,
        autocorrect: false,
        validator: (value) {
          final text = value ?? '';
          if (text.isEmpty) return 'Isi kata sandi.';
          if (widget.isNew && text.length < PasswordField.minLength)
            return 'Gunakan minimal ${PasswordField.minLength} karakter.';
          return widget.validator?.call(text);
        },
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: widget.isNew
              ? 'Minimal ${PasswordField.minLength} karakter'
              : null,
          suffixIcon: IconButton(
            tooltip:
                _visible ? 'Sembunyikan kata sandi' : 'Tampilkan kata sandi',
            onPressed: () => setState(() => _visible = !_visible),
            icon: Icon(
              _visible
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
          ),
        ),
      );
}

/// Rincian satu data beserta tindakannya. Tindakan menutup lembar lebih dulu.
Future<void> showDetailSheet(
  BuildContext context, {
  required String title,
  required String name,
  String? amount,
  Color? amountColor,
  required List<(String, Object?)> pairs,
  Object? raw,
  (String, VoidCallback)? destructive,
  (String, VoidCallback)? secondary,
  (String, VoidCallback)? primary,
}) =>
    showAppSheet<void>(context, (sheet) {
      final text = Theme.of(sheet).textTheme;
      VoidCallback run(VoidCallback action) => () {
            Navigator.pop(sheet);
            action();
          };
      return AppSheet(
        title: title,
        footer: Wrap(
          alignment: WrapAlignment.end,
          spacing: AppSpace.sm,
          runSpacing: AppSpace.xs,
          children: [
            if (destructive != null)
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(sheet).colorScheme.error,
                ),
                onPressed: run(destructive.$2),
                child: Text(destructive.$1),
              ),
            if (secondary != null)
              OutlinedButton(
                onPressed: run(secondary.$2),
                child: Text(secondary.$1),
              ),
            FilledButton(
              onPressed: primary == null
                  ? () => Navigator.pop(sheet)
                  : run(primary.$2),
              child: Text(primary?.$1 ?? 'Tutup'),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name,
                style: amount == null ? text.titleMedium : text.bodyLarge),
            if (amount != null)
              Text(
                amount,
                style: text.headlineMedium?.copyWith(
                  color: amountColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            const SizedBox(height: AppSpace.lg),
            KvList(pairs: pairs),
            RawJsonSection(value: raw),
          ],
        ),
      );
    });

/// Pilihan tunggal, misalnya periode. Mengembalikan null bila ditutup.
Future<T?> showOptionSheet<T>(
  BuildContext context, {
  required String title,
  required Map<T, String> options,
  required T selected,
}) =>
    showAppSheet<T>(
      context,
      (sheet) => AppSheet(
        title: title,
        body: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: AppSpace.md),
          children: [
            for (final option in options.entries)
              ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: AppSpace.xl),
                title: Text(option.value),
                selected: option.key == selected,
                trailing: option.key == selected
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () {
                  HapticFeedback.selectionClick();
                  Navigator.pop(sheet, option.key);
                },
              ),
          ],
        ),
      ),
    );

/// Periode terpilih dengan langkah mundur dan maju, dipakai transaksi dan
/// laporan. Panah disembunyikan bila periodenya tidak bisa digeser.
class PeriodBar extends StatelessWidget {
  final String label;
  final VoidCallback onPick;
  final VoidCallback? onPrevious, onNext;
  const PeriodBar({
    super.key,
    required this.label,
    required this.onPick,
    this.onPrevious,
    this.onNext,
  });

  @override
  Widget build(BuildContext context) => Row(
        children: [
          if (onPrevious != null)
            IconButton(
              tooltip: 'Periode sebelumnya',
              onPressed: onPrevious,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
          Expanded(
            child: TextButton.icon(
              onPressed: onPick,
              icon: const Icon(Icons.calendar_month_rounded, size: AppSpace.xl),
              label: Text(label, textAlign: TextAlign.center),
            ),
          ),
          if (onNext != null)
            IconButton(
              tooltip: 'Periode berikutnya',
              onPressed: onNext,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
        ],
      );
}
