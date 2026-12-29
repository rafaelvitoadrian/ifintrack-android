import 'package:flutter/material.dart';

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
  const PagedRows({
    super.key,
    required this.list,
    this.rows,
    required this.loadingText,
    required this.noun,
    required this.empty,
    required this.builder,
    this.errorHint,
  });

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
            child: rows.isEmpty
                ? empty
                : Column(
                    children: [
                      for (var i = 0; i < rows.length; i++) builder(i),
                    ],
                  ),
          ),
          if (list.hasMore && identical(rows, list.rows)) ...[
            const SizedBox(height: 6),
            if (list.moreError != null) ErrorBlock(error: list.moreError),
            OutlinedButton.icon(
              onPressed: list.loading || list.loadingMore
                  ? null
                  : list.loadMore,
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
            const SizedBox(height: 6),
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
