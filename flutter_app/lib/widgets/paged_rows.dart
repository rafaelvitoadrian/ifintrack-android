import 'package:flutter/material.dart';

import '../theme.dart';
import '../util/list_page.dart';
import 'common.dart';

/// Isi daftar bertahap: muat pertama, gagal, kosong, baris, lalu "Muat lagi".
class PagedRows extends StatelessWidget {
  final PagedList list;

  /// Pengganti baris [list], misalnya hanya kantong aktif; tanpa "Muat lagi".
  final List<JsonRow>? rows;
  final String loadingText;
  final String noun;
  final String? errorHint;
  final Widget empty;
  final Widget Function(int index) builder;

  /// Judul kelompok baris, misalnya tanggal. Tanpa ini semua baris satu kartu.
  final String Function(int index)? sectionOf;
  const PagedRows(
      {super.key,
      required this.list,
      this.rows,
      required this.loadingText,
      required this.noun,
      required this.empty,
      required this.builder,
      this.errorHint,
      this.sectionOf});

  Widget _groups(BuildContext context, int count) {
    final sections = <(String?, List<Widget>)>[];
    for (var i = 0; i < count; i++) {
      final section = sectionOf?.call(i);
      if (sections.isEmpty || sections.last.$1 != section) {
        sections.add((section, []));
      }
      sections.last.$2.add(builder(i));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, (title, children)) in sections.indexed) ...[
        if (title != null)
          Padding(
              padding: EdgeInsets.only(
                  top: i == 0 ? 0 : AppSpace.lg, bottom: AppSpace.sm),
              child:
                  Text(title, style: Theme.of(context).textTheme.labelMedium)),
        RowGroup(children: children)
      ]
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final rows = this.rows ?? list.rows;
    final next = list.total - rows.length;
    return WithLoading(
      loading: !list.loaded && list.error == null,
      error: list.error,
      errorHint: errorHint,
      onRetry: list.reload,
      text: loadingText,
      child: Column(
        children: [
          SizedBox(
            height: 4,
            child: list.loading ? const LinearProgressIndicator() : null,
          ),
          // Hasil filter sebelumnya diredupkan sampai hasil baru datang.
          Opacity(
            opacity: list.loading ? .5 : 1,
            child: rows.isEmpty ? empty : _groups(context, rows.length),
          ),
          if (list.hasMore && identical(rows, list.rows)) ...[
            const SizedBox(height: AppSpace.md),
            if (list.moreError != null) ErrorBlock(error: list.moreError),
            OutlinedButton.icon(
              onPressed:
                  list.loading || list.loadingMore ? null : list.loadMore,
              icon: list.loadingMore
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : const Icon(Icons.expand_more_rounded, size: 18),
              label: Text(
                list.loadingMore
                    ? 'Memuat…'
                    : next > 0
                        ? 'Muat ${next < pageSize ? next : pageSize} lagi'
                        : 'Muat lagi',
              ),
            ),
            const SizedBox(height: AppSpace.md),
            Text(
              '${rows.length} dari ${list.total} $noun',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ],
      ),
    );
  }
}
