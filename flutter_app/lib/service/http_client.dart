/// service/http_client.dart - Padanan services/http.js (web).
///
/// Perbedaan dari web: tidak ada mode proxy same-origin (mobile tidak bisa
/// memakai serve.js), jadi SEMUA request langsung ke <host><path>. CORS tidak
/// berlaku untuk aplikasi native, jadi ini justru lebih sederhana daripada web.
///
/// Perilaku yang dipertahankan:
///   - Daily Schedule: TANPA header Authorization (service itu tanpa JWT).
///   - Log request lewat subscriber (padanan useApiLog).
///   - Timeout terpisah baca (30s) vs tulis (240s).
///   - Parse JSON hanya bila content-type json; teks lain diteruskan mentah.
library;

import 'dart:async';
import 'dart:convert' show jsonDecode, jsonEncode, Encoding, utf8;

import 'package:http/http.dart' as http;
import '../config.dart';
import 'api_error.dart';
import 'diagnostics.dart';
import 'session_store.dart';

class HttpLogEntry {
  final String method, path, url, target;
  final int status, ms;
  final bool ok;
  final String? error;
  final Object? request, response;
  const HttpLogEntry({
    required this.method,
    required this.path,
    required this.url,
    required this.target,
    required this.status,
    required this.ms,
    required this.ok,
    this.error,
    this.request,
    this.response,
  });
}

/// Subscriber log (padanan onLog/emit di http.js).
final httpLogController = StreamController<HttpLogEntry>.broadcast();
Stream<HttpLogEntry> get httpLog => httpLogController.stream;

class RequestOpts {
  final Map<String, String>? query;
  final Object? json;
  final Map<String, String>? form;
  final List<int>? bodyBytes;
  final String?
      boundary; // multipart: nama file asli (dipakai sebagai filename)
  final Map<String, String>? headers;
  final bool raw;
  final String? host;
  final bool auth; // false -> tanpa Bearer
  final int? timeoutMs;

  const RequestOpts({
    this.query,
    this.json,
    this.form,
    this.bodyBytes,
    this.boundary,
    this.headers,
    this.raw = false,
    this.host,
    this.auth = true,
    this.timeoutMs,
  });
}

bool isDailySchedulePath(String path) =>
    RegExp(r'^\/dailyschedule(?:\/|$)', caseSensitive: false).hasMatch(path);

Uri buildUri(String path, String host, Map<String, String>? query) {
  final normalized = SessionStore.normalizeHost(host);
  final base = normalized.endsWith('/') && path.startsWith('/')
      ? normalized.substring(0, normalized.length - 1)
      : normalized;
  final uri = Uri.parse('$base$path');
  if (query == null || query.isEmpty) return uri;
  // Nilai null/kosong dilewati (padanan buildQuery web).
  final filtered = <String, String>{};
  query.forEach((k, v) {
    if (v.isNotEmpty) filtered[k] = v;
  });
  return uri.replace(queryParameters: filtered);
}

bool Function(String method, String path, String host)? requestPermissionCheck;
void Function()? onUnauthorized;

Future<ApiResponse> request(
    String method, String path, RequestOpts opts) async {
  final session = SessionStore.instance;
  final host = opts.host ?? session.host;
  final requestToken = session.token;
  if (requestPermissionCheck?.call(method, path, host) != true &&
      ['POST', 'PUT', 'PATCH', 'DELETE'].contains(method)) {
    throw ApiError('Profil izin tidak mengizinkan tindakan ini.', status: 403);
  }
  final url = buildUri(path, host, opts.query);
  final headers = <String, String>{...(opts.headers ?? {})};

  if (opts.auth && session.token.isNotEmpty) {
    headers['Authorization'] = 'Bearer $requestToken';
  }

  http.Response response;
  final started = DateTime.now();
  final timeout =
      Duration(milliseconds: opts.timeoutMs ?? Cfg.requestTimeoutMs);

  Future<http.Response> send(http.Client client) {
    if (opts.bodyBytes != null && opts.boundary != null) {
      // multipart: JANGAN set content-type manual - package menambah boundary.
      final req = http.MultipartRequest(method, url)
        ..headers.addAll(headers)
        ..files.add(http.MultipartFile.fromBytes('file', opts.bodyBytes!,
            filename: opts.boundary));
      return client.send(req).then(http.Response.fromStream);
    }
    if (opts.form != null) {
      headers['Content-Type'] =
          'application/x-www-form-urlencoded;charset=UTF-8';
      final body = opts.form!.entries
          .map((e) =>
              '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
          .join('&');
      final req = http.Request(method, url)
        ..headers.addAll(headers)
        ..body = body;
      return client.send(req).then(http.Response.fromStream);
    }
    if (opts.json != null) {
      headers['Content-Type'] = 'application/json';
      final req = http.Request(method, url)
        ..headers.addAll(headers)
        ..encoding = Encoding.getByName('utf-8')!
        ..body = jsonEncode(opts.json);
      return client.send(req).then(http.Response.fromStream);
    }
    final req = http.Request(method, url)..headers.addAll(headers);
    return client.send(req).then(http.Response.fromStream);
  }

  try {
    response = await send(httpClient).timeout(timeout);
  } on TimeoutException {
    final message =
        'Timeout ${((opts.timeoutMs ?? Cfg.requestTimeoutMs) / 1000).round()} detik menghubungi ${SessionStore.normalizeHost(host)}.';
    _emit(method, path, url, host, 0, started, false, message);
    throw ApiError(message, status: 0, url: '$url', method: method);
  } catch (e) {
    final message =
        'Tidak bisa menghubungi ${SessionStore.normalizeHost(host)}. '
        'Pastikan service hidup di host tersebut dan ponsel berada di jaringan yang sama.';
    _emit(method, path, url, host, 0, started, false, message);
    throw ApiError(message, status: 0, url: '$url', method: method);
  }

  if (response.statusCode == 401 &&
      host == session.host &&
      opts.auth &&
      requestToken.isNotEmpty &&
      session.token == requestToken) {
    onUnauthorized?.call();
  }
  final text = utf8.decode(response.bodyBytes, allowMalformed: true);
  Object? data = text;
  final contentType = response.headers['content-type'] ?? '';
  if (!opts.raw && text.isNotEmpty && contentType.contains('json')) {
    try {
      data = jsonDecode(text);
    } catch (_) {
      data = text;
    }
  }

  _emit(method, path, url, host, response.statusCode, started,
      response.statusCode >= 200 && response.statusCode < 300, null,
      request: opts.json, response: data);

  final flatHeaders = <String, String>{};
  response.headers.forEach((k, v) => flatHeaders[k.toLowerCase()] = v);

  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw ApiError(
      extractMessage(data, response.statusCode, method, path),
      status: response.statusCode,
      body: data,
      url: '$url',
      method: method,
      headers: flatHeaders,
    );
  }
  return ApiResponse(response.statusCode, data, text, flatHeaders);
}

/// Replaced by MockClient in contract tests; production keeps one pooled client.
http.Client httpClient = http.Client();

void _emit(String method, String path, Uri url, String host, int status,
    DateTime started, bool ok, String? error,
    {Object? request, Object? response}) {
  if (!diagnosticsAllowed ||
      !SessionStore.instance.debugMode ||
      !httpLogController.hasListener) return;
  httpLogController.add(HttpLogEntry(
    method: method,
    path: path,
    url: '$url',
    target: SessionStore.normalizeHost(host),
    status: status,
    ms: DateTime.now().difference(started).inMilliseconds,
    ok: ok,
    error: error,
    request: SessionStore.instance.debugMode ? redactLogValue(request) : null,
    response: SessionStore.instance.debugMode ? redactLogValue(response) : null,
  ));
}

Future<ApiResponse> get(String path, [RequestOpts? opts]) =>
    request('GET', path, opts ?? const RequestOpts());
Future<ApiResponse> post(String path, [RequestOpts? opts]) =>
    request('POST', path, opts ?? const RequestOpts());
Future<ApiResponse> put(String path, [RequestOpts? opts]) =>
    request('PUT', path, opts ?? const RequestOpts());
Future<ApiResponse> del(String path, [RequestOpts? opts]) =>
    request('DELETE', path, opts ?? const RequestOpts());

/// Logs must never retain credentials returned by older deployments.
Object? redactLogValue(Object? value, [int depth = 0]) {
  if (depth > 8) return '[nested]';
  if (value is Map)
    return <String, dynamic>{
      for (final e in value.entries)
        '${e.key}': RegExp(r'password|token|authorization|salt|pwdhash',
                    caseSensitive: false)
                .hasMatch('${e.key}')
            ? '[redacted]'
            : redactLogValue(e.value, depth + 1),
    };
  if (value is List)
    return value.take(100).map((v) => redactLogValue(v, depth + 1)).toList();
  if (value is String && value.length > 8000)
    return '${value.substring(0, 8000)}…';
  return value;
}
