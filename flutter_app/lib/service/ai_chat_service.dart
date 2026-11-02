import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config.dart';
import 'access_store.dart';
import 'api_error.dart';
import 'http_client.dart' show post, RequestOpts;
import 'session_store.dart';

const aiToolMenus = {
  'create_account': 'akun',
  'update_account': 'akun',
  'create_category': 'kategori',
  'update_category': 'kategori',
  'create_transaction': 'transaksi',
  'update_transaction': 'transaksi'
};

class AiCancelled implements Exception {}

/// Final display projection; execution arguments remain private in memory.
String visibleAiText(Object? value, {required bool diagnostics}) {
  final text = '${value ?? ''}';
  if (diagnostics) return text;
  if (RegExp(r'```|\{\s*"|^\s*[\[{][\s\S]*[\]}]\s*$', caseSensitive: false)
          .hasMatch(text) ||
      RegExp(r'\b(accountId|categoryId|transactionId|recordId|traceId|identRevision|identMaster|identEntity|internalreference|externalreference|fingerprint|sessionToken|lifecycleEntity|ID|ident)\b',
              caseSensitive: false)
          .hasMatch(text)) {
    return 'Rincian teknis disembunyikan. Tanyakan nama rekening, kategori, atau ringkasan transaksi.';
  }
  return text.replaceAll(
      RegExp(
          r'\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b',
          caseSensitive: false),
      '[referensi disembunyikan]');
}

bool visibleAiEntryLabel(Object? value) => !RegExp(
        r'\bID\b|ident|referensi|fingerprint|trace|token|payload|json|arguments',
        caseSensitive: false)
    .hasMatch('$value');

/// Each turn owns its client. Cancelling a chat never closes the app's API client.
class AiChatService {
  final http.Client Function() clientFactory;
  http.Client? _client;
  int _generation = 0;
  AiChatService({http.Client Function()? clientFactory})
      : clientFactory = clientFactory ?? http.Client.new;
  void cancel() {
    _generation++;
    _client?.close();
    _client = null;
  }

  Future<Map<String, dynamic>> ask(
      String question, List<Map<String, String>> history,
      {required void Function(String key, String label, String detail)
          onActivity}) async {
    if (!AccessStore.instance.can('ai', 'initiate'))
      throw ApiError('Profil izin tidak mengizinkan chat.', status: 403);
    final session = SessionStore.instance;
    final host = session.host, token = session.token, gateway = session.aiHost;
    if (gateway.trim().isEmpty) {
      throw ApiError(
          'Atur alamat gateway AI di Pengaturan untuk mengaktifkan chatbot.',
          status: 400);
    }
    cancel();
    final generation = _generation;
    final client = clientFactory();
    _client = client;
    bool current() =>
        generation == _generation &&
        session.host == host &&
        session.token == token &&
        session.aiHost == gateway;
    try {
      final request =
          http.Request('POST', Uri.parse('$gateway${Cfg.aiPrefix}/chat-stream'))
            ..headers['Content-Type'] = 'application/json; charset=utf-8'
            ..body = jsonEncode({
              'target': host,
              'token': token,
              'question': question,
              'history': history.length > 40
                  ? history.sublist(history.length - 40)
                  : history,
              'toolMode': true,
              'toolContextOnly': RegExp(
                      r'\b(buat|buatkan|bikin|tambah|tambahkan|catat|catatkan|ubah|ganti|edit|perbarui|update|create|add)\b',
                      caseSensitive: false)
                  .hasMatch(question),
              'localTime':
                  '${DateTime.now().toIso8601String()} (${DateTime.now().timeZoneOffset.inHours >= 0 ? '+' : ''}${DateTime.now().timeZoneOffset.inHours}:00)'
            });
      final response =
          await client.send(request).timeout(const Duration(seconds: 20));
      if (!current()) throw AiCancelled();
      if (response.statusCode != 200) {
        await response.stream.drain<void>();
        throw ApiError(
            response.statusCode == 401
                ? 'Sesi kedaluwarsa. Silakan masuk kembali.'
                : response.statusCode == 403
                    ? 'Profil izin tidak mengizinkan chat.'
                    : 'Gateway AI belum dapat dihubungi.',
            status: response.statusCode);
      }
      Map<String, dynamic>? result;
      var bytes = 0;
      await for (final line in response.stream
          .timeout(const Duration(seconds: 150))
          .map((chunk) {
            bytes += chunk.length;
            if (bytes > 2 * 1024 * 1024)
              throw ApiError('Respons chat terlalu besar.', status: 413);
            return chunk;
          })
          .transform(utf8.decoder)
          .transform(const LineSplitter())) {
        if (!current()) throw AiCancelled();
        if (line.trim().isEmpty) continue;
        final event = jsonDecode(line) as Map<String, dynamic>;
        if (event['type'] == 'activity')
          onActivity('${event['key']}', '${event['label']}',
              '${event['detail'] ?? ''}');
        if (event['type'] == 'error') {
          final data = event['data'] as Map?;
          throw ApiError(friendlyAiError(data?['code'], event['status']),
              status: event['status'] as int? ?? 502);
        }
        if (event['type'] == 'result')
          result = Map<String, dynamic>.from(event['data'] as Map);
      }
      if (!current()) throw AiCancelled();
      if (result == null ||
          result['answer'] is! String ||
          (result['answer'] as String).trim().isEmpty)
        throw ApiError('Layanan AI tidak mengembalikan jawaban. Coba kembali.',
            status: 502);
      if (result['recovered'] == true)
        throw ApiError(
            'Jawaban AI belum selesai divalidasi. Tidak ada perubahan disimpan; silakan coba kembali.',
            status: 502);
      return result;
    } catch (_) {
      if (!current()) throw AiCancelled();
      rethrow;
    } finally {
      client.close();
      if (identical(_client, client)) _client = null;
    }
  }

  Future<Map<String, dynamic>> _rpc(String method, Map<String, dynamic> params,
      {required String host,
      required String token,
      required String gateway}) async {
    final session = SessionStore.instance;
    if (session.host != host ||
        session.token != token ||
        session.aiHost != gateway) throw AiCancelled();
    final response = await post(
        '${Cfg.aiPrefix}/mcp',
        RequestOpts(host: gateway, auth: false, timeoutMs: 390000, headers: {
          'Authorization': 'Bearer $token',
          'x-akun-target': host,
          'MCP-Protocol-Version': '2025-11-25'
        }, json: {
          'jsonrpc': '2.0',
          'id': DateTime.now().microsecondsSinceEpoch,
          'method': method,
          'params': params
        }));
    if (session.host != host ||
        session.token != token ||
        session.aiHost != gateway) throw AiCancelled();
    final data = response.data;
    if (data is! Map || data['error'] != null)
      throw ApiError(
          'Tindakan belum terkonfirmasi. Periksa data sebelum mencoba lagi.',
          status: 502);
    final result = data['result'];
    if (result is! Map || result['isError'] == true)
      throw ApiError(
          'Usulan belum dapat divalidasi. Periksa rincian dan coba kembali.',
          status: 400);
    final value = result['structuredContent'];
    if (value is! Map)
      throw ApiError('Ringkasan tindakan tidak valid.', status: 502);
    return Map<String, dynamic>.from(value);
  }

  Future<Map<String, dynamic>> prepare(Map<String, dynamic> action) async {
    final menu = aiToolMenus[action['tool']];
    if (menu == null ||
        !AccessStore.instance.can(menu, 'initiate') ||
        !AccessStore.instance.can('ai', 'initiate'))
      throw ApiError('Profil izin tidak mengizinkan tindakan ini.',
          status: 403);
    final s = SessionStore.instance,
        host = SessionStore.instance.host,
        token = SessionStore.instance.token,
        gateway = SessionStore.instance.aiHost;
    final preview = await _rpc(
        'tools/call', {'name': 'prepare_action', 'arguments': action},
        host: host, token: token, gateway: gateway);
    if (preview['fingerprint'] is! String || preview['expiresAt'] is! num)
      throw ApiError('Ringkasan persetujuan tidak valid.', status: 502);
    return {
      ...preview,
      'sessionHost': host,
      'sessionToken': token,
      'sessionGateway': s.aiHost
    };
  }

  Future<Map<String, dynamic>> execute(
      Map<String, dynamic> preview, String requestId) async {
    final menu = aiToolMenus[preview['tool']];
    if (menu == null ||
        !AccessStore.instance.can(menu, 'initiate') ||
        !AccessStore.instance.can('ai', 'initiate'))
      throw ApiError('Profil izin tidak mengizinkan tindakan ini.',
          status: 403);
    if ((preview['expiresAt'] as num) < DateTime.now().millisecondsSinceEpoch)
      throw ApiError('Usulan kedaluwarsa. Kirim ulang permintaan.',
          status: 400);
    final result = await _rpc(
        'tools/call',
        {
          'name': preview['tool'],
          'arguments': preview['arguments'],
          '_meta': {
            'approval': {
              'fingerprint': preview['fingerprint'],
              'expiresAt': preview['expiresAt'],
              'requestId': requestId
            }
          }
        },
        host: preview['sessionHost'] as String,
        token: preview['sessionToken'] as String,
        gateway: preview['sessionGateway'] as String);
    if (result['ok'] != true)
      throw ApiError(
          'Hasil penyimpanan belum terkonfirmasi. Periksa data sebelum mengulang.',
          status: 502);
    return result;
  }
}

String friendlyAiError(Object? code, Object? status) => switch (code) {
      'AI_QUOTA_EXCEEDED' =>
        'Kuota layanan AI belum mencukupi. Coba setelah kuota diperbarui.',
      'AI_PROVIDER_AUTH' => 'Akses router AI perlu diperbarui oleh pengelola.',
      'AI_MODEL_NOT_ALLOWED' =>
        'Model AI yang dipilih belum tersedia untuk layanan ini.',
      'AI_CONTEXT_LIMIT' =>
        'Konteks terlalu panjang. Bersihkan percakapan lalu coba kembali.',
      'AI_RATE_LIMIT' =>
        'Layanan AI sedang membatasi permintaan. Coba beberapa saat lagi.',
      _ => status == 401
          ? 'Sesi kedaluwarsa. Silakan masuk kembali.'
          : 'Layanan AI belum dapat merespons. Tidak ada perubahan yang disimpan.',
    };
