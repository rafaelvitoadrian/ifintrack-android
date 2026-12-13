import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:akunkeuangan_mobile/service/ai_chat_service.dart';
import 'package:akunkeuangan_mobile/service/api_error.dart';
import 'package:akunkeuangan_mobile/service/session_store.dart';
import 'agent_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(mockStorage);
  setUp(allowAgent);
  test('public config probe never sends backend credentials before consent',
      () async {
    final service = AiChatService(
        clientFactory: () => MockClient((request) async {
              expect(request.headers.containsKey('Authorization'), false);
              expect(request.headers.containsKey('x-akun-target'), false);
              return http.Response('{"enabled":true}', 200);
            }));
    expect((await service.config())['enabled'], true);
  });
  test('direct agent auth headers and SSE text/tool projection match React',
      () async {
    http.Request? wire;
    final service = AiChatService(
        clientFactory: () => MockClient((request) async {
              wire = request;
              return http.Response(
                  ': keepalive\r\n\r\n${[
                    {'type': 'start', 'messageId': 'server-message'},
                    {'type': 'reasoning-delta', 'delta': 'hidden reasoning'},
                    {'type': 'text-start', 'id': 't'},
                    {
                      'type': 'text-delta',
                      'id': 't',
                      'delta': 'Saldo Rp25.000 🇮🇩'
                    },
                    {
                      'type': 'tool-input-available',
                      'toolCallId': 'call',
                      'toolName': 'prepare_finance_change',
                      'input': {'secret': 'never rendered'}
                    },
                    {
                      'type': 'tool-output-available',
                      'toolCallId': 'call',
                      'output': proposal()
                    },
                    {'type': 'finish'}
                  ].map((e) => 'data: ${jsonEncode(e)}\r\n\r\n').join()}data: [DONE]\r\n\r\n',
                  200,
                  headers: {
                    'content-type': 'text/event-stream; charset=utf-8'
                  });
            }));
    final answer = await service.stream(
        threadId,
        AgentMessage(id: 'client-id', role: 'user', parts: [
          {'type': 'text', 'text': 'Saldo saya?'}
        ]),
        onUpdate: (_) {});
    expect(
        wire!.url.toString(), 'https://agent.fixture.test/__akun/agent/chat');
    expect(wire!.headers['Authorization'], 'Bearer fixture-token');
    expect(wire!.headers['x-akun-target'], 'https://backend.fixture.test');
    expect(wire!.followRedirects, false);
    final payload = jsonDecode(wire!.body) as Map;
    expect(payload.keys.toSet(), {'threadId', 'messages', 'trigger'});
    expect(wire!.body, isNot(contains('fixture-token')));
    expect(answer.text, 'Saldo Rp25.000 🇮🇩');
    expect(answer.proposals.single['proposalId'], proposalId);
    expect(jsonEncode(answer.toJson()), isNot(contains('hidden reasoning')));
    expect(jsonEncode(answer.toJson()), isNot(contains('never rendered')));
  });
  test('incomplete SSE and HTML errors cannot become successful answers',
      () async {
    final broken = AiChatService(
        clientFactory: () => MockClient((_) async => http.Response(
            'data: {"type":"text-delta","id":"t","delta":"partial"}\n\n', 200,
            headers: {'content-type': 'text/event-stream'})));
    await expectLater(
        broken.stream(
            threadId,
            AgentMessage(id: 'u', role: 'user', parts: [
              {'type': 'text', 'text': 'Halo'}
            ]),
            onUpdate: (_) {}),
        throwsA(isA<ApiError>()));
    final html = AiChatService(
        clientFactory: () =>
            MockClient((_) async => http.Response('<html>proxy</html>', 502)));
    await expectLater(html.threads(), throwsA(isA<ApiError>()));
  });
  test('missing AI or resource permission prevents network writes', () async {
    var calls = 0;
    final service = AiChatService(clientFactory: () {
      calls++;
      return MockClient((_) async => http.Response('{}', 200));
    });
    await allowAgent(ai: false);
    await expectLater(service.createThread(), throwsA(isA<ApiError>()));
    expect(calls, 0);
    await allowAgent(writes: false);
    await expectLater(service.action(threadId, proposal(), decision: 'approve'),
        throwsA(isA<ApiError>()));
    expect(calls, 0);
  });
  test(
      'proposal validation and approval modes never auto-approve unknown tools',
      () {
    expect(mayAutoApprove('auto', 'create_transaction'), true);
    expect(mayAutoApprove('auto', 'update_transaction'), false);
    expect(mayAutoApprove('full', 'delete_user'), false);
    expect(
        financeProposal({
          'type': 'tool-prepare_finance_change',
          'state': 'output-available',
          'output': {'tool': 'delete_user'}
        }),
        null);
    expect(
        AgentMessage.fromJson({
          'id': '1',
          'role': 'assistant',
          'parts': [
            {'type': 'reasoning', 'text': 'hidden'},
            {'type': 'text', 'text': 'visible'}
          ]
        }).parts.length,
        1);
  });
  test(
      'changing session while reading discards response and never follows redirects',
      () async {
    final service = AiChatService(
        clientFactory: () => MockClient((_) async {
              await SessionStore.instance.setSession('changed', 'other');
              return http.Response('{"threads":[]}', 200);
            }));
    await expectLater(service.threads(), throwsA(isA<AiCancelled>()));
  });
}
