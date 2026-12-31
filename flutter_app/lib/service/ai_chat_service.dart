import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../config.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart' show parseDate;
import 'access_store.dart';
import 'api_error.dart';
import 'diagnostics.dart';
import 'session_store.dart';

const aiToolMenus = {
  'create_account': 'akun',
  'update_account': 'akun',
  'create_category': 'kategori',
  'update_category': 'kategori',
  'create_transaction': 'transaksi',
  'update_transaction': 'transaksi',
};
const approvalLabels = {
  'ask': 'Tanya selalu',
  'auto': 'Setujui untuk saya',
  'full': 'Akses penuh',
};
const approvalDescriptions = {
  'ask': 'Tinjau setiap penambahan dan edit sebelum disimpan.',
  'auto': 'Penambahan otomatis. Edit data tetap meminta persetujuan.',
  'full': 'Tambah dan edit otomatis sesuai izin akun Anda.',
};
bool mayAutoApprove(String mode, String tool) =>
    aiToolMenus.containsKey(tool) &&
    (mode == 'full' || (mode == 'auto' && tool.startsWith('create_')));
String validApprovalMode(Object? value) =>
    approvalLabels.containsKey(value) ? '$value' : 'ask';
bool isAgentId(Object? value) =>
    value is String &&
    RegExp(r'^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$',
            caseSensitive: false)
        .hasMatch(value);
String newMessageId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

class AiCancelled implements Exception {}

/// Satu baris hasil baca, dapat diubah sebelum disimpan.
class QuickEntryItem {
  String name;
  num amount;
  int direction;
  int? categoryId;
  DateTime date;
  QuickEntryItem(
      {required this.name,
      required this.amount,
      required this.direction,
      required this.categoryId,
      required this.date});

  static QuickEntryItem? tryParse(Map value) {
    final amount = toNum(value['amount']);
    final date = parseDate(value['date']);
    final type = value['type'];
    return amount == null || date == null || (type != 1 && type != 2)
        ? null
        : QuickEntryItem(
            name: '${value['name'] ?? ''}',
            amount: amount,
            direction: type,
            categoryId: toNum(value['categoryId'])?.toInt(),
            date: date);
  }
}

String visibleAiText(Object? value, {required bool diagnostics}) {
  var text = visibleTransactionNote(value);
  // A streamed chunk may stop before the closing bracket.
  text = text.replaceFirst(
      RegExp(r'\[IFINBANK:[^\]]*$', caseSensitive: false), '');
  final token = SessionStore.instance.token;
  if (token.isNotEmpty) text = text.replaceAll(token, '[token disembunyikan]');
  text = text.replaceAll(
      RegExp(r'\b(?:sk-|tip_)[A-Za-z0-9_-]{8,}'), '[kunci disembunyikan]');
  if (containsPrivateText(text) ||
      RegExp(r'```|\{\s*"|^\s*\[\s*(?:\{|\[|"|\d|true|false|null)',
              caseSensitive: false)
          .hasMatch(text) ||
      RegExp(r'\b((?:account|category|transaction|record|trace|user|thread|proposal|attachment|request)[_-]?id|id[_-]?(?:Akun|Kategori|Transaksi)|identRevision|identMaster|identEntity|internalreference|externalreference|fingerprint|sessionToken|lifecycleEntity|ID|ident)\b|#[0-9]+',
              caseSensitive: false)
          .hasMatch(text)) {
    return 'Rincian teknis disembunyikan. Tanyakan nama rekening, kategori, atau ringkasan transaksi.';
  }
  return text
      .replaceAll(RegExp(r'\s*Referensi:\s*\S+', caseSensitive: false), '')
      .replaceAll(
          RegExp(
              r'\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b',
              caseSensitive: false),
          '[referensi disembunyikan]');
}

bool visibleAiEntryLabel(Object? value) =>
    !isInternalIdentifier('$value') &&
    !isSensitiveField('$value') &&
    !RegExp(r'\bID\b|\b\w+Id\b|ident|referensi|fingerprint|trace|token|payload|json|arguments',
            caseSensitive: false)
        .hasMatch('$value');

class AgentMessage {
  String id;
  final String role;
  final List<Map<String, dynamic>> parts;
  final Map<String, dynamic> metadata;
  AgentMessage(
      {required this.id,
      required this.role,
      List<Map<String, dynamic>>? parts,
      Map<String, dynamic>? metadata})
      : parts = parts ?? [],
        metadata = metadata ?? {};
  factory AgentMessage.fromJson(Map value) {
    if (value['id'] is! String ||
        !['user', 'assistant'].contains(value['role']) ||
        value['parts'] is! List) {
      throw ApiError('Riwayat chat belum dapat dibaca. Coba muat ulang.');
    }
    final parts = <Map<String, dynamic>>[];
    for (final part in value['parts'] as List) {
      if (part is! Map ||
          part['type'] is! String ||
          (part['type'] == 'text' && part['text'] is! String)) {
        throw ApiError('Riwayat chat belum dapat dibaca. Coba muat ulang.');
      }
      if (!'${part['type']}'.startsWith('reasoning'))
        parts.add(Map<String, dynamic>.from(part));
    }
    return AgentMessage(
        id: value['id'],
        role: value['role'],
        parts: parts,
        metadata: value['metadata'] is Map
            ? Map<String, dynamic>.from(value['metadata'])
            : {});
  }
  String get text => parts
      .where((p) => p['type'] == 'text')
      .map((p) => p['text'] ?? '')
      .join('\n\n');
  bool get hasProposalPart => parts.any((p) =>
      p['type'] == 'tool-prepare_finance_change' ||
      (p['type'] == 'dynamic-tool' &&
          p['toolName'] == 'prepare_finance_change'));
  List<Map<String, dynamic>> get proposals =>
      parts.map(financeProposal).whereType<Map<String, dynamic>>().toList();
  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role,
        'parts': parts,
        if (metadata.isNotEmpty) 'metadata': metadata
      };
}

Map<String, dynamic>? financeProposal(Map part) {
  if (!(part['type'] == 'tool-prepare_finance_change' ||
          (part['type'] == 'dynamic-tool' &&
              part['toolName'] == 'prepare_finance_change')) ||
      part['state'] != 'output-available') return null;
  final value = part['output'];
  if (value is! Map ||
      !aiToolMenus.containsKey(value['tool']) ||
      !isAgentId(value['proposalId']) ||
      value['summary'] is! List ||
      (value['summary'] as List).isEmpty ||
      !(value['summary'] as List).every((v) =>
          v is Map &&
          v['label'] is String &&
          (v['label'] as String).trim().isNotEmpty &&
          (v['value'] is String || v['value'] is num))) return null;
  return Map<String, dynamic>.from(value);
}

/// AI SDK UIMessage SSE, shared with React's DefaultChatTransport.
class AgentStreamState {
  final message = AgentMessage(id: newMessageId(), role: 'assistant');
  bool finished = false;
  String phase = 'Menunggu respons model…';
  void accept(Map<String, dynamic> event) {
    final type = event['type'];
    if (type == 'start' && event['messageId'] is String)
      message.id = event['messageId'];
    if (type == 'message-metadata' && event['messageMetadata'] is Map)
      message.metadata
          .addAll(Map<String, dynamic>.from(event['messageMetadata']));
    if (type == 'text-start')
      message.parts.add({'type': 'text', 'id': event['id'], 'text': ''});
    if (type == 'text-delta') {
      var index = message.parts
          .indexWhere((p) => p['type'] == 'text' && p['id'] == event['id']);
      if (index < 0) {
        message.parts.add({'type': 'text', 'id': event['id'], 'text': ''});
        index = message.parts.length - 1;
      }
      message.parts[index]['text'] =
          '${message.parts[index]['text']}${event['delta'] is String ? event['delta'] : ''}';
      phase = 'Menyusun jawaban…';
    }
    if ([
      'tool-input-start',
      'tool-input-available',
      'tool-output-available',
      'tool-output-error',
      'tool-output-denied'
    ].contains(type)) {
      var index = message.parts
          .indexWhere((p) => p['toolCallId'] == event['toolCallId']);
      if (index < 0) {
        message.parts.add({
          'type': event['dynamic'] == true
              ? 'dynamic-tool'
              : 'tool-${event['toolName'] ?? 'unknown'}',
          'toolName': event['toolName'],
          'toolCallId': event['toolCallId']
        });
        index = message.parts.length - 1;
      }
      final part = message.parts[index];
      if (event['toolName'] is String) {
        part['toolName'] = event['toolName'];
        if (part['type'] != 'dynamic-tool')
          part['type'] = 'tool-${event['toolName']}';
      }
      part['state'] = const {
        'tool-input-start': 'input-streaming',
        'tool-input-available': 'input-available',
        'tool-output-available': 'output-available',
        'tool-output-error': 'output-error',
        'tool-output-denied': 'output-denied'
      }[type];
      if (type == 'tool-output-available') part['output'] = event['output'];
      phase = part['toolName'] == 'prepare_finance_change'
          ? 'Menyiapkan pratinjau…'
          : 'Membaca data keuangan…';
    }
    if (type == 'error')
      throw ApiError(
          event['errorText'] is String
              ? event['errorText']
              : 'Analisis belum selesai. Coba kembali.',
          status: 502);
    if (type == 'abort') throw AiCancelled();
    if (type == 'finish') finished = true;
  }
}

class AiChatService {
  final http.Client Function() clientFactory;
  final Set<http.Client> _clients = {};
  int _generation = 0;
  AiChatService({http.Client Function()? clientFactory})
      : clientFactory = clientFactory ?? http.Client.new;
  String get scope =>
      '${SessionStore.instance.host}\n${SessionStore.instance.token}\n${SessionStore.instance.aiHost}';
  void cancel() {
    _generation++;
    for (final c in _clients.toList()) {
      c.close();
    }
    _clients.clear();
  }

  void _allowed() {
    if (!AccessStore.instance.can('ai', 'initiate'))
      throw ApiError('Profil izin tidak mengizinkan chat.', status: 403);
    if (SessionStore.httpsOrigin(SessionStore.instance.aiHost) == null) {
      throw ApiError('Atur origin HTTPS agent-service di Pengaturan.',
          status: 400);
    }
  }

  String _threadPath(String id) {
    if (!isAgentId(id))
      throw ApiError('Percakapan tidak valid. Muat ulang riwayat.');
    return '/threads/$id';
  }

  Future<T> _using<T>(
      Future<T> Function(http.Client, bool Function()) action) async {
    _allowed();
    final bound = scope, generation = _generation, client = clientFactory();
    _clients.add(client);
    bool current() =>
        scope == bound &&
        generation == _generation &&
        AccessStore.instance.can('ai', 'initiate');
    try {
      final value = await action(client, current);
      if (!current()) throw AiCancelled();
      return value;
    } catch (_) {
      if (!current()) throw AiCancelled();
      rethrow;
    } finally {
      _clients.remove(client);
      client.close();
    }
  }

  http.Request _request(String method, String path) => http.Request(
      method, Uri.parse('${SessionStore.instance.aiHost}${Cfg.aiPrefix}$path'))
    ..followRedirects = false
    ..headers.addAll({
      'Content-Type': 'application/json',
      'Authorization': 'Bearer ${SessionStore.instance.token}',
      'x-akun-target': SessionStore.instance.host
    });
  Future<Map<String, dynamic>> _read(http.StreamedResponse response,
      {Duration timeout = const Duration(seconds: 60)}) async {
    final bytes = <int>[];
    await for (final chunk in response.stream.timeout(timeout)) {
      if (bytes.length + chunk.length > 2 * 1024 * 1024)
        throw ApiError('Respons chat terlalu besar.', status: 413);
      bytes.addAll(chunk);
    }
    if (response.statusCode == 204) return {};
    Object? data;
    try {
      data = jsonDecode(utf8.decode(bytes));
    } catch (_) {/* Proxy failures may return HTML. */}
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = response.statusCode == 401
          ? 'Sesi kedaluwarsa. Silakan masuk kembali.'
          : data is Map && data['error'] is String
              ? data['error'] as String
              : 'Asisten belum dapat dihubungi. Coba kembali.';
      throw ApiError(message, status: response.statusCode);
    }
    if (data is! Map)
      throw ApiError('Respons asisten belum dapat dibaca. Coba muat ulang.',
          status: 502);
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> request(String method, String path,
          [Map<String, dynamic>? body]) =>
      _using((client, current) async {
        final request = _request(method, path);
        if (body != null) request.body = jsonEncode(body);
        return _read(
            await client.send(request).timeout(const Duration(seconds: 30)));
      });
  Future<Map<String, dynamic>> config() => _using((client, current) async {
        final request = _request('GET', '/config');
        // Public capability discovery must precede consent without sending a token.
        request.headers.remove('Authorization');
        request.headers.remove('x-akun-target');
        return _read(
            await client.send(request).timeout(const Duration(seconds: 20)));
      });
  /// Membaca catatan bebas menjadi daftar transaksi untuk diperiksa. Tidak ada
  /// yang disimpan di sini.
  Future<List<QuickEntryItem>> quickEntry(int account, String text) =>
      _using((client, current) async {
        // Model perlu waktu berpikir.
        const patience = Duration(seconds: 120);
        final request = _request('POST', '/quick-entry')
          ..body = jsonEncode({'accountId': account, 'text': text});
        final Map<String, dynamic> result;
        try {
          result =
              await _read(await client.send(request).timeout(patience));
        } on TimeoutException {
          throw ApiError('Tebby terlalu lama membaca catatan. Coba lagi.');
        } on ApiError catch (e) {
          throw e.status == 404
              ? ApiError(
                  'Server Tebby belum mendukung fitur ini. Catat manual dulu.',
                  status: 404)
              : e;
        }
        final items = [
          if (result['items'] is List)
            for (final item in (result['items'] as List).whereType<Map>())
              ?QuickEntryItem.tryParse(item)
        ];
        if (items.isEmpty) {
          throw ApiError('Tidak ada transaksi yang terbaca. '
              'Tulis nama dan nominalnya.');
        }
        return items;
      });
  Future<List<Map<String, dynamic>>> threads() async {
    final result = await request('GET', '/threads');
    if (result['threads'] is! List ||
        !(result['threads'] as List).every(
            (t) => t is Map && isAgentId(t['id']) && t['title'] is String)) {
      throw ApiError('Daftar chat belum dapat dibaca. Coba muat ulang.');
    }
    return (result['threads'] as List)
        .take(20)
        .map((v) => Map<String, dynamic>.from(v as Map))
        .toList();
  }

  Future<Map<String, dynamic>> createThread() =>
      request('POST', '/threads', {});
  Future<Map<String, dynamic>> thread(String id) =>
      request('GET', _threadPath(id));
  Future<Map<String, dynamic>> updateThread(
          String id, Map<String, dynamic> values) =>
      request('PATCH', _threadPath(id), values);
  Future<void> deleteThread(String id) async {
    await request('DELETE', _threadPath(id));
  }

  Future<Map<String, dynamic>> action(
      String thread, Map<String, dynamic> proposal,
      {String? decision, bool automatic = false}) async {
    if (!isAgentId(proposal['proposalId']))
      throw ApiError('Usulan tidak valid. Muat ulang chat.');
    if (decision == 'approve' &&
        (!aiToolMenus.containsKey(proposal['tool']) ||
            !AccessStore.instance
                .can(aiToolMenus[proposal['tool']]!, 'initiate'))) {
      throw ApiError('Profil izin tidak mengizinkan perubahan ini.',
          status: 403);
    }
    final result = await request(
        decision == null ? 'GET' : 'POST',
        '${_threadPath(thread)}/actions/${proposal['proposalId']}',
        decision == null
            ? null
            : {'decision': decision, if (automatic) 'automatic': true});
    if (!['pending', 'applying', 'applied', 'declined', 'expired', 'unknown']
        .contains(result['status']))
      throw ApiError('Status usulan belum dapat diverifikasi.');
    return result;
  }

  Future<AgentMessage> stream(String thread, AgentMessage user,
          {required void Function(AgentStreamState) onUpdate,
          bool regenerate = false,
          String? continuationProposalId}) =>
      _using((client, current) async {
        _threadPath(thread);
        if (user.text.trim().isEmpty || user.text.length > 2000)
          throw ApiError('Pesan harus berisi 1–2.000 karakter.');
        final request = _request('POST', '/chat')
          ..headers['Accept'] = 'text/event-stream'
          ..body = jsonEncode({
            'threadId': thread,
            'messages': [user.toJson()],
            'trigger': regenerate ? 'regenerate-message' : 'submit-message',
            if (user.metadata['attachment'] is Map)
              'attachmentId': user.metadata['attachment']['id'],
            if (continuationProposalId != null)
              'continuationProposalId': continuationProposalId
          });
        final response =
            await client.send(request).timeout(const Duration(seconds: 35));
        if (response.statusCode != 200) {
          await _read(response);
          throw ApiError('Jawaban belum tersedia.');
        }
        if (!(response.headers['content-type'] ?? '')
            .contains('text/event-stream')) {
          await response.stream.drain<void>();
          throw ApiError('Format stream asisten belum sesuai.', status: 502);
        }
        final state = AgentStreamState();
        var bytes = 0;
        final data = <String>[];
        var done = false;
        void dispatch() {
          if (data.isEmpty) return;
          final value = data.join('\n');
          data.clear();
          if (value == '[DONE]') {
            done = true;
            return;
          }
          final event = jsonDecode(value);
          if (event is! Map) throw ApiError('Stream asisten tidak valid.');
          state.accept(Map<String, dynamic>.from(event));
          onUpdate(state);
        }

        final deadline = DateTime.now().add(const Duration(seconds: 310));
        await for (final line in response.stream
            .timeout(const Duration(seconds: 70))
            .map((chunk) {
              bytes += chunk.length;
              if (bytes > 2 * 1024 * 1024 || DateTime.now().isAfter(deadline))
                throw ApiError(
                    'Analisis mencapai batas ukuran atau waktu. Coba persempit pertanyaan.');
              return chunk;
            })
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
          if (!current()) throw AiCancelled();
          if (line.isEmpty) {
            dispatch();
            if (done) break;
          } else if (line.startsWith('data:'))
            data.add(line.substring(5).replaceFirst(RegExp(r'^ '), ''));
        }
        dispatch();
        if (!state.finished ||
            (state.message.text.trim().isEmpty &&
                state.message.proposals.isEmpty))
          throw ApiError('Jawaban terputus. Muat ulang riwayat atau coba lagi.',
              status: 502);
        return state.message;
      });
  Future<Map<String, dynamic>> upload(
          String thread, Uint8List bytes, String name, String mediaType,
          {String? id, int? page}) =>
      _using((client, current) async {
        if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024)
          throw ApiError('Ukuran file harus 1 byte hingga 5 MB.');
        if (id != null &&
            (!isAgentId(id) || page == null || page < 1 || page > 10))
          throw ApiError('Halaman lampiran tidak valid.');
        final request = _request('POST',
            '${_threadPath(thread)}/attachments${id == null ? '' : '/$id/pages/$page'}')
          ..headers['Content-Type'] = mediaType
          ..headers['x-file-name'] = Uri.encodeComponent(name)
          ..bodyBytes = bytes;
        final result = await _read(
            await client.send(request).timeout(const Duration(seconds: 180)),
            timeout: const Duration(seconds: 180));
        if (!isAgentId(result['id']) ||
            result['name'] is! String ||
            !['application/pdf', 'image/jpeg', 'image/png']
                .contains(result['mediaType']) ||
            result['pages'] is! int ||
            result['pages'] < 1 ||
            result['pages'] > 10 ||
            result['ready'] is! bool ||
            result['ocrPages'] is! List ||
            !(result['ocrPages'] as List)
                .every((p) => p is int && p >= 1 && p <= result['pages']))
          throw ApiError(
              'Data lampiran belum dapat diverifikasi. Unggah kembali.');
        return result;
      });
  Future<void> discardAttachment(String thread, String id) async {
    if (!isAgentId(id)) return;
    await request('DELETE', '${_threadPath(thread)}/attachments/$id');
  }
}
