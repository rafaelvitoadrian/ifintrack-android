import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:akunkeuangan_mobile/service/access_store.dart';
import 'package:akunkeuangan_mobile/service/ai_chat_service.dart';
import 'package:akunkeuangan_mobile/service/chat_media.dart';
import 'package:akunkeuangan_mobile/service/http_client.dart';
import 'package:akunkeuangan_mobile/service/session_store.dart';

const threadId = '11111111-1111-4111-8111-111111111111';
const proposalId = '22222222-2222-4222-8222-222222222222';
const attachmentId = '33333333-3333-4333-8333-333333333333';

class NoFiles extends PathProviderPlatform {
  @override
  Future<String?> getApplicationSupportPath() async => null;
}

Future<void> allowAgent(
    {bool ai = true,
    bool writes = true,
    bool logging = false,
    String? users}) async {
  PathProviderPlatform.instance = NoFiles();
  httpClient = MockClient((request) async => http.Response(
      jsonEncode([
        {
          'userRoles': [
            {
              'userRoleFunctions': [
                for (final name in [
                  if (ai) 'AI Chatbot',
                  if (writes) ...['AkunKeuangan', 'Category', 'Transaction'],
                  if (logging) 'API Logging',
                  if (users != null) 'UserAccount'
                ])
                  {
                    'function': {'functionName': name},
                    'accessLevel': {
                      'accessLevelName':
                          name == 'UserAccount' ? users : 'Initiate'
                    }
                  }
              ]
            }
          ]
        }
      ]),
      200,
      headers: {'content-type': 'application/json'}));
  await SessionStore.instance.setHost('https://backend.fixture.test');
  await SessionStore.instance.setAiHost('https://agent.fixture.test');
  await SessionStore.instance.setSession('fixture-token', 'fixture-user');
  await AccessStore.instance.load();
}

void mockStorage() {
  PathProviderPlatform.instance = NoFiles();
  FlutterSecureStorage.setMockInitialValues({});
}

Map<String, dynamic> proposal() => {
      'tool': 'create_transaction',
      'proposalId': proposalId,
      'summary': [
        {'label': 'Keterangan', 'value': 'Makan siang'},
        {'label': 'Nominal', 'value': 'Rp25.000'},
        {'label': 'ID', 'value': 'internal-987'}
      ]
    };

class FakeAgent extends AiChatService {
  final _nonce = newMessageId();
  @override
  String get scope => '${super.scope}\n$_nonce';
  int calls = 0,
      writes = 0,
      created = 0,
      deletes = 0,
      uploads = 0,
      discarded = 0,
      continuation = 0;
  String mode = 'ask', title = 'Belanja bulan ini', actionStatus = 'pending';
  AgentMessage? lastUser;
  List<AgentMessage> saved = [];
  Completer<AgentMessage>? pending;
  void Function(AgentStreamState)? update;
  final states = <String>[];
  @override
  Future<Map<String, dynamic>> config() async =>
      {'enabled': true, 'readOnly': false};
  @override
  Future<List<Map<String, dynamic>>> threads() async => [
        {'id': threadId, 'title': title, 'approvalMode': mode}
      ];
  @override
  Future<Map<String, dynamic>> createThread() async {
    created++;
    saved = [];
    mode = 'ask';
    return {
      'threadId': threadId,
      'title': 'Percakapan baru',
      'approvalMode': 'ask'
    };
  }

  @override
  Future<Map<String, dynamic>> thread(String id) async => {
        'title': title,
        'approvalMode': mode,
        'messages': saved.map((m) => m.toJson()).toList()
      };
  @override
  Future<Map<String, dynamic>> updateThread(
      String id, Map<String, dynamic> values) async {
    title = values['title'] ?? title;
    mode = values['approvalMode'] ?? mode;
    return {'title': title, 'approvalMode': mode};
  }

  @override
  Future<void> deleteThread(String id) async {
    deletes++;
    saved = [];
  }

  @override
  Future<AgentMessage> stream(String thread, AgentMessage user,
      {required void Function(AgentStreamState) onUpdate,
      bool regenerate = false,
      String? continuationProposalId}) {
    calls++;
    lastUser = user;
    update = onUpdate;
    if (continuationProposalId != null) continuation++;
    if (!regenerate && continuationProposalId == null) saved.add(user);
    pending = Completer<AgentMessage>();
    final state = AgentStreamState()
      ..accept({
        'type': 'tool-input-start',
        'toolName': 'read_finance_data',
        'toolCallId': 'fixture-read'
      });
    onUpdate(state);
    return pending!.future;
  }

  void finish({bool withProposal = false}) {
    final state = AgentStreamState()
      ..accept({'type': 'text-start', 'id': 'text'})
      ..accept({
        'type': 'text-delta',
        'id': 'text',
        'delta': 'Pengeluaran **Rp25.000**.'
      });
    if (withProposal) {
      state.accept({
        'type': 'tool-input-available',
        'toolName': 'prepare_finance_change',
        'toolCallId': 'write'
      });
      state.accept({
        'type': 'tool-output-available',
        'toolCallId': 'write',
        'output': {...proposal(), 'proposalId': newMessageId()}
      });
    }
    state.accept({'type': 'finish'});
    update!(state);
    saved.add(state.message);
    pending!.complete(state.message);
  }

  @override
  void cancel() {
    super.cancel();
    if (pending != null && !pending!.isCompleted)
      pending!.completeError(AiCancelled());
  }

  @override
  Future<Map<String, dynamic>> action(String thread, Map<String, dynamic> p,
      {String? decision, bool automatic = false}) async {
    if (decision == 'approve') {
      writes++;
      actionStatus = 'applied';
      states.add(automatic ? 'automatic' : 'manual');
    }
    if (decision == 'decline') actionStatus = 'declined';
    return {'status': actionStatus, 'continuationStarted': false};
  }

  @override
  Future<Map<String, dynamic>> upload(
      String thread, Uint8List bytes, String name, String mediaType,
      {String? id, int? page}) async {
    uploads++;
    return {
      'id': attachmentId,
      'name': 'mutasi.pdf',
      'mediaType': 'application/pdf',
      'pages': 2,
      'ready': page != null,
      'ocrPages': page == null ? [2] : []
    };
  }

  @override
  Future<void> discardAttachment(String thread, String id) async {
    discarded++;
  }
}

class FakeMedia extends ChatMedia {
  Completer<ChatFile?>? pendingPick;
  int rendered = 0, released = 0;
  @override
  Future<Map<String, bool>> capabilities() async =>
      {'files': true, 'speech': true};
  @override
  Future<ChatFile?> pick() async => pendingPick != null
      ? pendingPick!.future
      : ChatFile('mutasi.pdf', 'application/pdf', Uint8List.fromList([1, 2, 3]),
          cacheId: 'fixture-cache');
  @override
  Future<Uint8List> renderPage(int page, {String? cacheId}) async {
    rendered++;
    return Uint8List.fromList([255, 216, 255, 217]);
  }

  @override
  Future<void> release({String? cacheId}) async {
    released++;
  }

  @override
  Future<String?> dictate(String language) async => 'Ringkas pengeluaran';
}
