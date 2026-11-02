import 'package:flutter/material.dart';
import '../theme.dart';
import '../util/columnar.dart' show toNum;
import '../util/transaction_filters.dart';

/// Searchable, wrapping choices. Changing direction resets the search and selection.
class CategorySelector extends StatefulWidget {
  final List<Map<String, dynamic>> categories;
  final int direction;
  final Object? selectedId;
  final ValueChanged<Object?> onChanged;
  const CategorySelector(
      {super.key,
      required this.categories,
      required this.direction,
      this.selectedId,
      required this.onChanged});
  @override
  State<CategorySelector> createState() => _CategorySelectorState();
}

class _CategorySelectorState extends State<CategorySelector> {
  final _search = TextEditingController();
  var _expanded = false;
  @override
  void didUpdateWidget(CategorySelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.direction != widget.direction) {
      _search.clear();
      _expanded = false;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final available =
        categoriesForDirection(widget.categories, widget.direction);
    final query = _search.text.trim().toLowerCase();
    final filtered = available
        .where((c) => '${c['category_name']}'.toLowerCase().contains(query))
        .toList();
    // Keep an existing choice visible even when it falls outside the first page.
    filtered.sort((a, b) {
      if (widget.selectedId != null) {
        final aSelected = toNum(a['id']) == toNum(widget.selectedId);
        final bSelected = toNum(b['id']) == toNum(widget.selectedId);
        if (aSelected != bSelected) return aSelected ? -1 : 1;
      }
      return '${a['category_name']}'.compareTo('${b['category_name']}');
    });
    final shown = _expanded || query.isNotEmpty ? filtered : filtered.take(6);
    final income = widget.direction == 1;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: Text('Kategori ${income ? 'pemasukan' : 'pengeluaran'}',
                style: Theme.of(context).textTheme.titleSmall)),
        if (widget.selectedId != null)
          TextButton(
              onPressed: () => widget.onChanged(null),
              child: const Text('Hapus'))
      ]),
      const SizedBox(height: 6),
      if (available.isNotEmpty) ...[
        TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
                hintText: 'Cari kategori…',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Bersihkan pencarian',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(_search.clear)))),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final category in shown)
            ChoiceChip(
                showCheckmark: false,
                avatar: Icon(
                    widget.selectedId != null &&
                            toNum(widget.selectedId) == toNum(category['id'])
                        ? Icons.check_circle_rounded
                        : categoryIcon('${category['category_name']}',
                            income: income),
                    size: 20,
                    color: AppColors.chipFor('${category['category_name']}')),
                label: Text('${category['category_name'] ?? 'Kategori'}',
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                selected: widget.selectedId != null &&
                    toNum(widget.selectedId) == toNum(category['id']),
                onSelected: (selected) =>
                    widget.onChanged(selected ? toNum(category['id']) : null))
        ]),
        if (filtered.isEmpty)
          const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('Kategori tidak ditemukan. Coba kata kunci lain.')),
        if (filtered.length > 6 && query.isEmpty)
          TextButton.icon(
              onPressed: () => setState(() => _expanded = !_expanded),
              icon: Icon(_expanded
                  ? Icons.expand_less_rounded
                  : Icons.expand_more_rounded),
              label: Text(_expanded
                  ? 'Tampilkan lebih sedikit'
                  : 'Lihat semua ${filtered.length} kategori')),
      ] else
        Text(
            'Belum ada kategori ${income ? 'pemasukan' : 'pengeluaran'}. Anda tetap dapat mencatat tanpa kategori.',
            style: Theme.of(context).textTheme.bodySmall),
    ]);
  }
}

IconData categoryIcon(String name, {required bool income}) {
  final text = name.toLowerCase();
  if (RegExp('makan|minum|kopi|food|cafe').hasMatch(text))
    return Icons.restaurant_rounded;
  if (RegExp('gaji|salary|bonus').hasMatch(text)) return Icons.work_rounded;
  if (RegExp('internet|wifi|kuota|pulsa').hasMatch(text))
    return Icons.wifi_rounded;
  if (RegExp('transfer').hasMatch(text)) return Icons.swap_horiz_rounded;
  if (RegExp('lain|other').hasMatch(text)) return Icons.category_rounded;
  if (RegExp('transport|bensin|parkir').hasMatch(text))
    return Icons.directions_car_rounded;
  if (RegExp('belanja|shopping').hasMatch(text))
    return Icons.shopping_bag_rounded;
  if (RegExp('rumah|sewa|listrik').hasMatch(text)) return Icons.home_rounded;
  if (RegExp('kesehatan|obat').hasMatch(text)) return Icons.favorite_rounded;
  if (RegExp('hiburan|liburan').hasMatch(text))
    return Icons.celebration_rounded;
  if (RegExp('invest|tabung').hasMatch(text)) return Icons.savings_rounded;
  return income ? Icons.south_west_rounded : Icons.north_east_rounded;
}
