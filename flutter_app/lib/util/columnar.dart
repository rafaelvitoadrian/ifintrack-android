/// Parser respons tabular text/plain; Accept application/json dapat ditolak 406.
/// Header Name/Type dipisahkan TAB; baris dengan jumlah kolom berbeda tetap posisional.

final _descriptorHead = RegExp(r'^Name=[^;\t]+;Type=-?\d+');
final _descriptorPair = RegExp(r'Name=([^;\t]+);Type=(-?\d+)');

/// Type backend: 1 varchar, 2 timestamp, 4 angka, 6 string.
class ColumnSpec {
  final String name;
  final int type;
  const ColumnSpec(this.name, this.type);
}

/// Metadata setelah Type, seperti Visibility, diabaikan.
List<ColumnSpec> parseColumnDescriptor(String desc) {
  final cols = <ColumnSpec>[];
  for (final m in _descriptorPair.allMatches(desc)) {
    cols.add(ColumnSpec(m.group(1)!.trim(), int.parse(m.group(2)!)));
  }
  return cols;
}

Map<String, dynamic> zipColumns(List<ColumnSpec> cols, String line) {
  final values = line.split('\t');
  final row = <String, dynamic>{};
  for (var i = 0; i < cols.length; i++) {
    var v = i < values.length ? values[i] : '';
    if (cols[i].type == 4 && v.isNotEmpty) {
      final n = num.tryParse(v);
      row[cols[i].name] = n ?? v;
    } else {
      row[cols[i].name] = v;
    }
  }
  return row;
}

bool _isColumnar(Map<String, dynamic> row) =>
    row.length == 1 && _descriptorHead.hasMatch(row.keys.first);

/// Bentuk JSON single-key {"<descriptor>": "<nilai>"} -> baris objek.
Map<String, dynamic> denormalizeRow(Map<String, dynamic> row) {
  if (!_isColumnar(row)) return row;
  final key = row.keys.first;
  return zipColumns(parseColumnDescriptor(key), '${row[key]}');
}

/// text/plain -> array of object (padanan parseColumnarText).
List<Map<String, dynamic>> parseColumnarText(String text) {
  final lines =
      text.split(RegExp(r'\r?\n')).where((l) => l.isNotEmpty).toList();
  if (lines.isEmpty) return [];
  if (!_descriptorHead.hasMatch(lines.first)) return _parseCsvFallback(lines);
  final cols = parseColumnDescriptor(lines.first);
  return lines.skip(1).map((l) => zipColumns(cols, l)).toList();
}

/// Cadangan CSV koma (deployment yang memformat lain).
List<Map<String, dynamic>> _parseCsvFallback(List<String> lines) {
  if (lines.length < 2) return [];
  List<String> split(String line) {
    final out = <String>[];
    var cur = '';
    var quoted = false;
    for (var i = 0; i < line.length; i++) {
      final c = line[i];
      if (quoted) {
        if (c == '"') {
          if (i + 1 < line.length && line[i + 1] == '"') {
            cur += '"';
            i++;
          } else {
            quoted = false;
          }
        } else {
          cur += c;
        }
      } else if (c == '"') {
        quoted = true;
      } else if (c == ',') {
        out.add(cur);
        cur = '';
      } else {
        cur += c;
      }
    }
    out.add(cur);
    return out.map((s) => s.trim()).toList();
  }

  final header = split(lines.first);
  return lines.skip(1).map((line) {
    final cells = split(line);
    final row = <String, dynamic>{};
    for (var i = 0; i < header.length; i++) {
      row[header[i]] = i < cells.length ? cells[i] : '';
    }
    return row;
  }).toList();
}

/// Respons daftar dapat berupa pembungkus data/rows/records/content/items/result,
/// objek tunggal, teks columnar, daftar langsung, atau nilai kosong.
List<Map<String, dynamic>> rowsOf(Object? data) {
  if (data == null || data == '') return [];
  if (data is List) {
    return data
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .map(denormalizeRow)
        .toList();
  }
  if (data is String) return parseColumnarText(data);
  if (data is Map) {
    final map = Map<String, dynamic>.from(data);
    const keys = ['data', 'rows', 'records', 'content', 'items', 'result'];
    for (final k in keys) {
      if (map[k] is List) {
        return (map[k] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    }
    for (final k in keys) {
      if (map[k] is Map) {
        final nested = rowsOf(map[k]);
        if (nested.isNotEmpty) return nested;
      }
    }
    if (map.isEmpty) return [];
    return [map];
  }
  return [];
}

/// "2025-03-31" / "20250331" -> "20250331" (endpoint mengharapkan tanpa hubung).
String toScheduleDay(Object? value) {
  if (value == null) return '';
  final digits = '$value'.trim().replaceAll(RegExp(r'\D'), '');
  return digits.length == 8 ? digits : '$value'.trim();
}

num? toNum(Object? v) {
  if (v == null || v == '') return null;
  return num.tryParse('$v');
}
