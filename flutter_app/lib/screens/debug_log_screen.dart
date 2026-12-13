/// Log diagnostik hanya tersedia bagi user berizin API Logging.
library;

import 'package:flutter/material.dart';
import '../service/diagnostics.dart';
import '../service/access_store.dart';
import '../service/session_store.dart';
import 'package:flutter/services.dart';

import '../service/debug_log.dart';
import '../service/http_client.dart';
import '../theme.dart';
import '../widgets/common.dart';

class DebugLogScreen extends StatefulWidget {
  const DebugLogScreen({super.key});

  @override
  State<DebugLogScreen> createState() => _DebugLogScreenState();
}

class _DebugLogScreenState extends State<DebugLogScreen> {
  String _filter = '';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable:
          Listenable.merge([AccessStore.instance, SessionStore.instance]),
      builder: (context, _) => _buildAuthorized(context));

  Widget _buildAuthorized(BuildContext context) {
    if (!diagnosticsAllowed || !SessionStore.instance.debugMode) {
      return Scaffold(
        appBar: AppBar(),
        body: const SafeArea(
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(AppSpace.lg),
              child: Text('Log tidak lagi tersedia.'),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Log API'),
        actions: [
          IconButton(
            tooltip: 'Hapus log',
            onPressed: () {
              DebugLog.instance.clear();
              setState(() {});
            },
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: DebugLog.instance,
        builder: (context, _) {
          final entries = DebugLog.instance.entries.where((e) {
            final q = _filter.trim().toLowerCase();
            if (q.isEmpty) return true;
            return '${e.method} ${visibleDiagnosticUrl(e.path)} ${e.status}'
                .toLowerCase()
                .contains(q);
          }).toList();

          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: ListSearchField(
                label: 'Cari di log',
                hint: 'Metode, alamat, atau status',
                onChanged: (v) => setState(() => _filter = v),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(children: [
                Expanded(
                  child: Text(
                    '${entries.length} dari ${DebugLog.instance.entries.length} request '
                    '(maks ${DebugLog.maxEntries} terakhir)',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: entries.isEmpty
                  ? SingleChildScrollView(
                      child: EmptyState(
                      icon: Icons.receipt_long_outlined,
                      text: _filter.trim().isEmpty
                          ? 'Belum ada permintaan tercatat.'
                          : 'Tidak ada log yang cocok.',
                      hint: _filter.trim().isEmpty
                          ? 'Buka layar lain lalu kembali ke sini.'
                          : 'Coba kata kunci lain.',
                    ))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: entries.length,
                      itemBuilder: (context, i) =>
                          _EntryCard(entry: entries[i]),
                    ),
            ),
          ]);
        },
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  final HttpLogEntry entry;
  const _EntryCard({required this.entry});

  @override
  Widget build(BuildContext context) {
    final tone = entry.status == 0 || entry.status >= 500
        ? 'error'
        : entry.ok
            ? 'success'
            : 'warn';
    final color = toneColor(context, tone);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppCard(
        padding: EdgeInsets.zero,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            shape: const Border(),
            collapsedShape: const Border(),
            leading: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: toneSoft(context, tone),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                entry.method,
                style: TextStyle(
                  fontFamily: AppTypography.family,
                  fontSize: Theme.of(context).textTheme.labelSmall?.fontSize,
                  fontWeight: FontWeight.w700,
                  color: readableTextColor(context, color,
                      background: Color.alphaBlend(toneSoft(context, tone),
                          Theme.of(context).cardTheme.color!)),
                ),
              ),
            ),
            title: Text(
              visibleDiagnosticUrl(entry.path),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            subtitle: Text(
              '${entry.status == 0 ? 'GAGAL' : entry.status} · ${entry.ms}ms'
              '${entry.error == null ? '' : ' · ${safeErrorText(entry.error)}'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
            ),
            children: [
              _UrlRow(url: entry.url),
              if (entry.request != null) ...[
                const SizedBox(height: 8),
                _label(context, 'Request body'),
                const SizedBox(height: 4),
                JsonViewer(value: entry.request),
              ],
              const SizedBox(height: 8),
              _label(context, 'Response'),
              const SizedBox(height: 4),
              JsonViewer(value: entry.response),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(BuildContext context, String text) => Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
            ),
      );
}

class _UrlRow extends StatelessWidget {
  final String url;
  const _UrlRow({required this.url});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Expanded(
        child: Text(
          visibleDiagnosticUrl(url),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ),
      IconButton(
        tooltip: 'Salin URL',
        onPressed: () {
          Clipboard.setData(ClipboardData(text: visibleDiagnosticUrl(url)));
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('URL disalin.')),
          );
        },
        icon: const Icon(Icons.copy_rounded, size: 16),
      ),
    ]);
  }
}
