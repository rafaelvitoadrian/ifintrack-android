"""Verify the packaged agent transport and native media channel without network calls."""
import argparse
import hashlib
import json
import zipfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument('--output', required=True)
parser.add_argument('apks', nargs='+')
args = parser.parse_args()
results = []
for name in args.apks:
    path = Path(name)
    with zipfile.ZipFile(path) as archive:
        assert archive.testzip() is None, path.name
        apps = [entry for entry in archive.namelist() if entry.endswith('/libapp.so')]
        assert apps, path.name
        for entry in apps:
            data = archive.read(entry)
            assert b'https://akunkeuangan-finance-agent.bloksbgt.workers.dev' in data, path.name
            assert b'/__akun/agent' in data, path.name
            assert b'ifintract-ai-gateway.bloksbgt.workers.dev' not in data, path.name
            assert b'/__akun/ai/chat-stream' not in data, path.name
        assert any(b'ifintract/chat_media' in archive.read(entry)
                   for entry in archive.namelist() if entry.endswith('.dex')), path.name
    results.append({'file': path.name, 'bytes': path.stat().st_size,
                    'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
                    'agent_default_embedded': True, 'legacy_gateway_absent': True,
                    'native_chat_media_channel': True})
Path(args.output).write_text(json.dumps(results, indent=2), encoding='utf-8')
print(f'{len(results)} APKs contain the agent endpoint and media channel; legacy gateway absent.')
