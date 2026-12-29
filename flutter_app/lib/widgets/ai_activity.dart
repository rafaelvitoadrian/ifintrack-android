import 'dart:async';
import 'package:flutter/material.dart';
import '../theme.dart';

import 'package:flutter/services.dart';
import '../service/access_store.dart';
import '../service/ai_chat_service.dart' show visibleAiText;

class AiStep {
  final String key, label, detail;
  final DateTime started;
  DateTime? ended;
  AiStep(this.key, this.label, this.detail) : started = DateTime.now();
}

/// Observable application events only; never private model reasoning.
class AiActivity extends ChangeNotifier {
  final started = DateTime.now();
  final List<AiStep> steps = [];
  DateTime? ended;
  String status = 'running';
  String? model;
  void step(String key, String label, [String detail = '']) {
    if (ended != null) return;
    if (steps.isNotEmpty &&
        steps.last.key == key &&
        steps.last.detail == detail) return;
    if (steps.isNotEmpty) steps.last.ended = DateTime.now();
    steps.add(AiStep(key, label, detail));
    if (steps.length > 20) steps.removeAt(0);
    notifyListeners();
  }

  void finish(String value, {String? model}) {
    ended = DateTime.now();
    status = value;
    this.model = model ?? this.model;
    if (steps.isNotEmpty) steps.last.ended = ended;
    notifyListeners();
  }

  String get label => status == 'running'
      ? (steps.isEmpty ? 'Menyiapkan permintaan' : steps.last.label)
      : status == 'waiting'
          ? 'Menunggu persetujuan'
          : status == 'done'
              ? 'Proses selesai'
              : status == 'partial'
                  ? 'Analisis sebagian'
                  : status == 'cancelled'
                      ? 'Proses dihentikan'
                      : 'Permintaan belum selesai';
  String get elapsed => duration((ended ?? DateTime.now()).difference(started));
  String get transcript => [
        visibleAiText(label, diagnostics: AccessStore.instance.can('log')),
        ...steps.map((s) =>
            '${visibleAiText(s.label, diagnostics: AccessStore.instance.can('log'))}${AccessStore.instance.can('log') ? '\n${visibleAiText(s.detail, diagnostics: true)}' : ''}'),
        if (model != null && AccessStore.instance.can('log')) 'Model: $model'
      ].join('\n\n');
  static String duration(Duration d) => d.inSeconds < 60
      ? '${d.inSeconds} dtk'
      : '${d.inMinutes} m ${d.inSeconds % 60} dtk';
}

class AiActivityButton extends StatelessWidget {
  final AiActivity activity;
  const AiActivityButton({super.key, required this.activity});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: activity,
      builder: (context, _) => TextButton(
          onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              showDragHandle: true,
              builder: (_) => AiActivitySheet(activity: activity)),
          style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(
                activity.status == 'running'
                    ? Icons.hourglass_top_rounded
                    : Icons.history_rounded,
                size: 17),
            const SizedBox(width: 8),
            Flexible(
                child: Text(
                    visibleAiText(activity.label,
                        diagnostics: AccessStore.instance.can('log')),
                    maxLines: 2)),
            const SizedBox(width: 8),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 18)
          ])));
}

class AiActivitySheet extends StatefulWidget {
  final AiActivity activity;
  const AiActivitySheet({super.key, required this.activity});
  @override
  State<AiActivitySheet> createState() => _AiActivitySheetState();
}

class _AiActivitySheetState extends State<AiActivitySheet> {
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (widget.activity.ended != null) {
        _timer?.cancel();
        return;
      }
      if (mounted && widget.activity.ended == null) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: widget.activity,
      builder: (context, _) => SizedBox(
          height: MediaQuery.sizeOf(context).height * .72,
          child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 4, 22, 24),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Expanded(
                          child: Text('Detail proses',
                              style: Theme.of(context).textTheme.titleLarge)),
                      IconButton(
                          tooltip: 'Salin detail proses',
                          icon: const Icon(Icons.copy_rounded),
                          onPressed: () => Clipboard.setData(
                              ClipboardData(text: widget.activity.transcript))),
                      IconButton(
                          tooltip: 'Tutup detail proses',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded))
                    ]),
                    const SizedBox(height: 4),
                    Text(
                        '${visibleAiText(widget.activity.label, diagnostics: AccessStore.instance.can('log'))} · ${widget.activity.elapsed}',
                        style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 16),
                    Expanded(
                        child: ListView(children: [
                      for (final step in widget.activity.steps)
                        Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHighest
                                        .withValues(alpha: .5),
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.lg),
                                    border: Border.all(
                                        color: Theme.of(context).dividerColor)),
                                child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                          step.ended == null
                                              ? Icons.more_horiz_rounded
                                              : Icons.check_rounded,
                                          size: 20,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary),
                                      const SizedBox(width: 12),
                                      Expanded(
                                          child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                            Text(
                                                visibleAiText(step.label,
                                                    diagnostics: AccessStore
                                                        .instance
                                                        .can('log')),
                                                style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.w600)),
                                            if (step.detail.isNotEmpty &&
                                                AccessStore.instance
                                                    .can('log')) ...[
                                              const SizedBox(height: 8),
                                              SelectableText(
                                                  visibleAiText(step.detail,
                                                      diagnostics: true),
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall)
                                            ],
                                            const SizedBox(height: 8),
                                            Text(
                                                AiActivity.duration((step
                                                            .ended ??
                                                        DateTime.now())
                                                    .difference(step.started)),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .labelSmall)
                                          ]))
                                    ]))),
                      if (widget.activity.model != null &&
                          AccessStore.instance.can('log'))
                        Text('Model: ${widget.activity.model}',
                            style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 12),
                      Text(
                          'Aktivitas aplikasi yang teramati. Detail ini tidak memuat penalaran internal model.',
                          style: Theme.of(context).textTheme.bodySmall),
                    ])),
                  ]))));
}
