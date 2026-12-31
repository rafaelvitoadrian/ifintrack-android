/// Format uang dan tanggal mengikuti konvensi lokal backend.
import 'dart:convert' show base64, jsonDecode, utf8;
import 'dart:io' show Platform;

final _thousand = RegExp(r'\B(?=(\d{3})+(?!\d))');

/// fmtMoney: Rp dengan pemisah ribuan, tanpa desimal (id-ID, IDR).
String fmtMoney(Object? value, {bool wrap = false}) {
  final n = num.tryParse('${value ?? ''}') ?? 0;
  var s = n.abs().round().toString();
  s = s.replaceAllMapped(_thousand, (m) => '.${m.group(0)}');
  // Display-only breaks keep thousands groups intact on narrow balance cards.
  if (wrap) s = s.replaceAll('.', '.\u200B');
  return '${n < 0 ? '-' : ''}Rp$s';
}

/// Rupiah bertanda +/− untuk nilai bergerak (padanan fmtSignedMoney).
String fmtSignedMoney(Object? value, {bool positiveIsIncome = true}) {
  final n = num.tryParse('${value ?? ''}') ?? 0;
  final sign = positiveIsIncome == (n >= 0) ? '+' : '−';
  return '$sign${fmtMoney(n.abs())}';
}

/// compactMoney: Rp 1,2 jt / Rp 3,4 M (untuk chart).
String compactMoney(Object? value) {
  final amount = num.tryParse('${value ?? ''}') ?? 0;
  final a = amount.abs();
  String short(double value, int digits) =>
      value.toStringAsFixed(digits).replaceAll('.', ',');
  if (a >= 1e9) return 'Rp${short(amount / 1e9, 1)} M';
  if (a >= 1e6) {
    final digits = (amount >= 1e7 || amount <= -1e7) ? 0 : 1;
    return 'Rp${short(amount / 1e6, digits)} jt';
  }
  if (a >= 1e3) return 'Rp${(amount / 1e3).round()} rb';
  return 'Rp${amount.round()}';
}

/// parseDate web: "yyyy-MM-ddTHH:mm:ss" dianggap waktu LOKAL (backend
/// @JsonFormat), bukan UTC. Perilaku dipertahankan persis.
DateTime? parseDate(Object? value) {
  if (value == null || value == '') return null;
  if (value is num) return DateTime.fromMillisecondsSinceEpoch(value.toInt());
  final s = '${value}'.trim();
  if (s.isEmpty || s == 'null') return null;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})(?::(\d{2}))?')
      .firstMatch(s);
  if (m != null) {
    return DateTime(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
      int.parse(m.group(4)!),
      int.parse(m.group(5)!),
      int.parse(m.group(6) ?? '0'),
    );
  }
  final dOnly = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
  if (dOnly != null) {
    return DateTime(int.parse(dOnly.group(1)!), int.parse(dOnly.group(2)!),
        int.parse(dOnly.group(3)!));
  }
  return DateTime.tryParse(s);
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des'
];

String _two(int n) => n.toString().padLeft(2, '0');

/// "16 Okt 2026"
String fmtDate(Object? value) {
  final d = parseDate(value);
  if (d == null) return 'Belum ada';
  return '${_two(d.day)} ${_months[d.month - 1]} ${d.year}';
}

/// "16 Okt 2026, 14:30" (24 jam) - padanan fmtDateTime.
String fmtDateTime(Object? value) {
  final d = parseDate(value);
  if (d == null) return 'Belum ada';
  return '${_two(d.day)} ${_months[d.month - 1]} ${d.year}, ${_two(d.hour)}:${_two(d.minute)}';
}

/// "yyyy-MM-ddTHH:mm:ss" - format API transaksi (@JsonFormat backend).
String toApiDateTime(DateTime d) =>
    '${d.year}-${_two(d.month)}-${_two(d.day)}T${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';

/// "yyyy-MM-ddTHH:mm" untuk nilai awal form datetime.
String toDateTimeLocal(DateTime d) =>
    '${d.year}-${_two(d.month)}-${_two(d.day)}T${_two(d.hour)}:${_two(d.minute)}';

/// "yyyy-MM-dd" dari value tanggal apa pun (perbandingan rentang).
String dateOnly(Object? value) {
  if (value == null) return '';
  final s = '$value';
  final cut = s.length >= 10 ? s.substring(0, 10) : s;
  return RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(cut) ? cut : '';
}

/// Fallback tanggal efektif: createdDate -> revisionEffectiveFrom ->
/// lastUpdateTime -> updatedDate (persis web).
Object? effectiveDate(Map<String, dynamic> record) =>
    record['createdDate'] ??
    record['revisionEffectiveFrom'] ??
    record['lastUpdateTime'] ??
    record['updatedDate'];

/// Padanan decodeJwt (sessionStore.js): decode payload tanpa verifikasi
/// signature - hanya untuk display TTL / expiry, bukan untuk otorisasi.
Map<String, dynamic>? decodeJwt(String token) {
  final parts = token.split('.');
  if (parts.length != 3) return null;
  final normalized = parts[1].replaceAll('-', '+').replaceAll('_', '/');
  final padded = normalized + '=' * ((4 - normalized.length % 4) % 4);
  try {
    final json = utf8.decode(base64.decode(padded));
    final decoded = jsonDecode(json);
    return decoded is Map<String, dynamic> ? decoded : null;
  } catch (_) {
    return null;
  }
}

bool get isMobileDarkDefault => Platform.isAndroid || Platform.isIOS;
