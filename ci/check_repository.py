"""Fail if generated files or private signing/provider material are tracked."""
import subprocess
from pathlib import PurePosixPath

result = subprocess.run(['git', 'ls-files', '-z'], capture_output=True, check=True)
paths = result.stdout.decode().split('\0')
blocked = []
for path in filter(None, paths):
    p = PurePosixPath(path)
    if (any(part in {'.secrets', '.local-sdk', '.local-android', 'node_modules', '.ci-cache',
                    '.ci-artifacts', '.dart_tool', '.cxx', '.externalNativeBuild', '.wrangler', '.worker-build',
                    'build', 'dist', 'graphify-out'} for part in p.parts)
            or p.name in {'local.properties', 'keystore.properties', 'key.properties'}
            or p.suffix.lower() in {'.jks', '.keystore', '.p12', '.p8'}
            or p.name.startswith('.dev.vars')
            or (p.name.startswith('.env') and not p.name.endswith(('.example', '.sample')))):
        blocked.append(path)
if blocked:
    raise SystemExit('Remove private/generated files from Git tracking:\n' + '\n'.join(blocked))
print('Tracked paths contain no blocked signing, secret, SDK or artifact directories.')
