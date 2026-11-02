"""Live chatbot smoke: reads finance data and validates proposals, never executes writes."""
import json
import os
from pathlib import Path
import time
import urllib.request
import urllib.parse
import urllib.error

gateway = 'http://127.0.0.1:3001'
backend = os.environ.get('IFINTRACK_TEST_HOST', 'http://192.168.100.210:9091')
out = Path('dist/qa/chatbot-v1.2.0')
out.mkdir(parents=True, exist_ok=True)
def request(url, data=None, headers=None):
    return urllib.request.urlopen(urllib.request.Request(url, data=data, headers=headers or {}), timeout=180)

with request(backend + '/api/v1/user/loginv2', urllib.parse.urlencode({
    'email': os.environ['IFINTRACK_TEST_USER'], 'password': os.environ['IFINTRACK_TEST_PASSWORD']}).encode()) as response:
    token = json.load(response)['token']
with request(gateway + '/__akun/ai/config') as response:
    config = json.load(response)
summary = {'gateway_status': response.status, 'model': config.get('active', {}).get('model'),
           'mastra_enabled': config.get('mastraEnabled'), 'cases': []}
history = []
for question, context_only in [
    ('Ringkas pengeluaran seluruh rekening saya. Jika data sebagian, jelaskan keterbatasannya. Jawab singkat dalam bahasa Indonesia.', False),
    ('Buat akun keuangan bernama Uji Preview Chat. Siapkan usulan saja dan jangan klaim sudah tersimpan.', True),
]:
    started = time.perf_counter()
    payload = {'target': backend, 'token': token, 'question': question, 'history': history,
               'toolMode': True, 'toolContextOnly': context_only, 'localTime': '2026-10-23T23:00:00+07:00'}
    case = {'mode': 'proposal' if context_only else 'analysis', 'activities': [], 'ok': False}
    try:
        with request(gateway + '/__akun/ai/chat-stream', json.dumps(payload).encode(), {'Content-Type': 'application/json'}) as response:
            for line in response:
                frame = json.loads(line)
                if frame['type'] == 'activity':
                    case['activities'].append({'key': frame.get('key'), 'label': frame.get('label')})
                    print('Activity:', frame.get('label'), flush=True)
                if frame['type'] == 'error':
                    case['error'] = {'status': frame.get('status'), 'code': frame.get('data', {}).get('code')}
                if frame['type'] == 'result':
                    data = frame['data']
                    case.update({'ok': bool(data.get('answer')) and not data.get('recovered'), 'recovered': bool(data.get('recovered')), 'model': data.get('model'),
                                 'answer_length': len(data.get('answer', '')), 'partial': data.get('stats', {}).get('partial'),
                                 'account_count': len(data.get('accounts', [])), 'action_count': len(data.get('actions', []))})
                    # Store only this user's requested answer, no financial rows or credentials.
                    (out / ('answer-' + case['mode'] + '.md')).write_text(data.get('answer', ''), encoding='utf-8')
                    history = [{'role': 'user', 'content': question}, {'role': 'assistant', 'content': data.get('answer', '')}]
                    if data.get('actions'):
                        action = data['actions'][0]
                        rpc = {'jsonrpc': '2.0', 'id': 1, 'method': 'tools/call',
                               'params': {'name': 'prepare_action', 'arguments': action}}
                        headers = {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + token,
                                   'x-akun-target': backend, 'MCP-Protocol-Version': '2025-11-25'}
                        with request(gateway + '/__akun/ai/mcp', json.dumps(rpc).encode(), headers) as preview_response:
                            result = json.load(preview_response)
                            preview = result.get('result', {}).get('structuredContent', {})
                            case['preview_valid'] = bool(preview.get('fingerprint'))
                            case['preview_tool'] = preview.get('tool')
                            # No invocation of execute/write tools follows.
    except urllib.error.HTTPError as exc:
        case['error'] = {'status': exc.code}
    except Exception as exc:
        case['error'] = {'type': type(exc).__name__}
    case['ms'] = round((time.perf_counter() - started) * 1000)
    summary['cases'].append(case)
    print(json.dumps(case), flush=True)
(out / 'live-chat.json').write_text(json.dumps(summary, indent=2), encoding='utf-8')
print('No business records were written.')
