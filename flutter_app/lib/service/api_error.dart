/// service/api_error.dart - Padanan services/authError.js (web):
/// kelas error API + penanda error proxy + ekstraksi pesan server.
library;

import 'diagnostics.dart';

/// Respons yang dibuat proxy (target tidak terjangkau) ditandai header ini;
/// harus dibedakan dari HTTP error asli dari backend.
const proxyErrorHeader = 'x-akun-proxy-error';

class ApiError implements Exception {
  final String _message;
  String get message => safeErrorText(_message);
  final int status;
  final Object? body;
  final String url;
  final String method;
  final Map<String, String> headers;
  final String? hint;

  ApiError(
    String message, {
    this.status = 0,
    this.body,
    this.url = '',
    this.method = '',
    Map<String, String>? headers,
    this.hint,
  })  : _message = message,
        headers = headers ?? const {};

  /// isNetwork web: status 0 berarti tidak pernah sampai ke backend.
  bool get isNetwork => status == 0;

  bool get isProxyError =>
      headers.keys.any((k) => k.toLowerCase() == proxyErrorHeader);

  @override
  String toString() => message;
}

/// extractMessage web: pesan dari body error/message/detail, atau teks pendek,
/// atau pesan baku per status HTTP.
///
/// `response` ikut dibaca: beberapa controller backend (mis.
/// /api/v2/user dengan akses kurang) membalas
/// `{"response":"User have insufficient accesslevel for function ..."}`
/// tanpa field error/message, sehingga tanpa ini pengguna hanya melihat
/// "Request gagal (406)" tanpa sebab.
String extractMessage(Object? payload, int status, String method, String path) {
  if (payload is Map) {
    for (final k in ['error', 'message', 'detail', 'response']) {
      final v = payload[k];
      if (v != null && '$v'.isNotEmpty) return '$v';
    }
  }
  if (payload is String && payload.trim().isNotEmpty) {
    final t = payload.trim();
    return t.length < 300 ? t : '${t.substring(0, 300)}…';
  }
  if (status == 401)
    return 'Unauthorized. Token tidak ada / kedaluwarsa / host salah.';
  if (status == 403) return 'Forbidden. Endpoint ini butuh role khusus.';
  if (status == 404) return 'Not found: $method $path';
  if (status == 405) return 'Method not allowed: $method $path';
  if (status == 406) {
    return 'Ditolak server (406) pada $method $path. Biasanya karena hak akses '
        'akun ini tidak mencukupi untuk fungsi tersebut.';
  }
  if (status >= 500) return 'Server error ($status) pada $method $path';
  return 'Request gagal ($status)';
}

class ApiResponse {
  final int status;
  final Object? data;
  final String text;
  final Map<String, String> headers;
  const ApiResponse(this.status, this.data, this.text, this.headers);
}
