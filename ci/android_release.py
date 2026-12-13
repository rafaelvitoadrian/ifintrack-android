"""Signed Android artifacts; no store upload, no provider key, no debug key fallback."""
import base64
import hashlib
import os
import shutil
import subprocess
import tempfile
from pathlib import Path
from urllib.parse import urlsplit


def origin(value):
    value = value.strip()
    url = urlsplit(value)
    if (url.scheme != 'https' or not url.hostname or url.username or url.password
            or url.query or url.fragment or url.path not in ('', '/')):
        raise ValueError('API_HOST and AGENT_HOST must be HTTPS origins without credentials or paths.')
    return value.rstrip('/')


def property_value(value):
    out = ''
    for char in value:
        if char in '\\=:#! ': out += '\\' + char
        elif char == '\n': out += '\\n'
        elif char == '\r': out += '\\r'
        elif char == '\t': out += '\\t'
        elif ord(char) > 126:
            raw = char.encode('utf-16-be')
            out += ''.join('\\u' + raw[i:i+2].hex() for i in range(0, len(raw), 2))
        else: out += char
    return out


def version_code(env):
    run_number = (env['GITHUB_RUN_NUMBER'] if env.get('GITHUB_ACTIONS') == 'true'
                  else env['CI_PIPELINE_IID'])
    value = int(env.get('ANDROID_VERSION_CODE_BASE') or '5000') + int(run_number)
    if not 1 <= value <= 2100000000:
        raise ValueError('Android versionCode is outside the supported range.')
    return value


def main():
    env = os.environ.copy()
    if env.get('GITHUB_ACTIONS') == 'true':
        if env.get('GITHUB_REF_TYPE') != 'tag':
            raise ValueError('GitHub release signing requires a tag.')
    elif env.get('CI_COMMIT_REF_PROTECTED') != 'true':
        raise ValueError('Release signing requires a protected GitLab branch/tag.')
    flavor = env.get('ANDROID_FLAVOR', '')
    if flavor not in ('basic', 'notifications'):
        raise ValueError('Unsupported Android flavor.')
    required = ['API_HOST', 'AGENT_HOST', 'ANDROID_KEYSTORE_BASE64',
                'ANDROID_STORE_PASSWORD', 'ANDROID_KEY_PASSWORD', 'ANDROID_KEY_ALIAS']
    if any(not env.get(key) for key in required):
        raise ValueError('Missing required release variables; see docs/GITHUB_CI.md or docs/GITLAB_CI.md.')
    api, agent = origin(env['API_HOST']), origin(env['AGENT_HOST'])
    number = version_code(env)
    root = Path(__file__).resolve().parents[1]
    app = root / 'flutter_app'
    properties = app / 'android/keystore.properties'
    if properties.exists():
        raise ValueError('Signing properties must not be committed; CI creates its own temporary file.')
    env['IFINTRACK_QA'] = '0'
    env['IFINTRACK_ALLOW_CLEARTEXT'] = '0'
    os.umask(0o077)
    try:
        with tempfile.TemporaryDirectory(prefix='ifintract-sign-') as directory:
            key = Path(directory) / 'upload.jks'
            key.write_bytes(base64.b64decode(env['ANDROID_KEYSTORE_BASE64'], validate=True))
            values = {'storeFile': str(key), 'storePassword': env['ANDROID_STORE_PASSWORD'],
                      'keyPassword': env['ANDROID_KEY_PASSWORD'], 'keyAlias': env['ANDROID_KEY_ALIAS']}
            properties.write_text(''.join(k + '=' + property_value(v) + '\n' for k, v in values.items()), encoding='ascii')
            arguments = ['--release', '--flavor', flavor, '--build-number', str(number),
                         '--dart-define=API_HOST=' + api, '--dart-define=AGENT_HOST=' + agent]
            for kind in ('apk', 'appbundle'):
                subprocess.run(['flutter', 'build', kind, *arguments], cwd=app, env=env, check=True)
            output = root / '.ci-artifacts'
            output.mkdir(exist_ok=True)
            sources = [app / f'build/app/outputs/flutter-apk/app-{flavor}-release.apk',
                       app / f'build/app/outputs/bundle/{flavor}Release/app-{flavor}-release.aab']
            hashes = []
            for source in sources:
                name = f'iFintract-{flavor}-{number}{source.suffix}'
                target = output / name
                shutil.copyfile(source, target)
                hashes.append(hashlib.sha256(target.read_bytes()).hexdigest() + '  ' + name)
            (output / 'SHA256SUMS.txt').write_text('\n'.join(hashes) + '\n')
    finally:
        properties.unlink(missing_ok=True)


if __name__ == '__main__':
    main()
