"""Local bundle checks using existing Gradle bundletool dependencies."""
import glob
import json
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from audit_apk import inspect

bundle, output = map(Path, sys.argv[1:3])
output.mkdir(parents=True, exist_ok=True)
jars = glob.glob('/root/.gradle/caches/modules-2/files-2.1/**/*.jar', recursive=True)
jars.sort(key=lambda s: 0 if '/bundletool/1.17.1/' in s else 1)
result = subprocess.run(['java', '-cp', ':'.join(jars),
    'com.android.tools.build.bundletool.BundleToolMain', 'dump', 'manifest',
    '--bundle=' + str(bundle)], capture_output=True, text=True, check=True)
(output / 'aab-manifest.xml').write_text(result.stdout)
root = ET.fromstring(result.stdout)
ns = '{http://schemas.android.com/apk/res/android}'
assert root.attrib['package'] == 'com.vito.ifintract.basic'
assert root.find('uses-sdk').attrib[ns + 'targetSdkVersion'] == '36'
app = root.find('application')
assert app.attrib[ns + 'usesCleartextTraffic'] == 'false'
assert app.attrib[ns + 'allowBackup'] == 'false'
assert 'NotificationListenerService' not in result.stdout
inventory = inspect(bundle)
assert inventory['zip_crc_error'] is None
assert not inventory['credential_named_entries']
for library in inventory['native_libraries']:
    if '/arm64-v8a/' in library['path'] or '/x86_64/' in library['path']:
        assert library['load_alignment']
        assert all(value >= 16384 for value in library['load_alignment'])
signature = subprocess.run(['jarsigner', '-verify', str(bundle)],
    capture_output=True, text=True, check=True)
assert 'jar verified' in signature.stdout
(output / 'aab-signature.log').write_text(signature.stdout)
(output / 'aab-inventory.json').write_text(json.dumps(inventory, indent=2))
print('AAB: API36, basic package, HTTPS only, backup disabled, no bank listener, valid signature/ZIP; 64-bit ELF loads aligned >=16KB.')
