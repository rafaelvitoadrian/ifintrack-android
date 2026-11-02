"""Check packaged privacy boundaries, identity and signatures of both flavors."""
import argparse
import os
import json
import subprocess
import zipfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument('--tools', required=True)
parser.add_argument('--output', required=True)
parser.add_argument('apks', nargs='+')
args = parser.parse_args()
results = []
for name in args.apks:
    path = Path(name)
    basic = '-basic-' in path.name
    expected = 'com.vito.ifintract.basic' if basic else 'com.vito.ifintract'
    expected_label = 'iFintract' if basic else 'iFintract Notifikasi'
    def run(tool, *parameters):
        if os.name == 'nt' and tool == 'apksigner':
            java = str(Path(os.environ['JAVA_HOME']) / 'bin/java.exe')
            command = [java, '-jar', str(Path(args.tools) / 'lib/apksigner.jar')]
        else:
            command = [str(Path(args.tools) / (tool + ('.exe' if os.name == 'nt' else '')))]
        return subprocess.run([*command, *parameters], capture_output=True, text=True)
    manifest = run('aapt', 'dump', 'xmltree', str(path), 'AndroidManifest.xml')
    badging = run('aapt', 'dump', 'badging', str(path))
    signature = run('apksigner', 'verify', str(path))
    assert manifest.returncode == badging.returncode == signature.returncode == 0, path.name
    post = 'android.permission.POST_NOTIFICATIONS' in manifest.stdout
    listener = 'android.service.notification.NotificationListenerService' in manifest.stdout
    with zipfile.ZipFile(path) as archive:
        assert archive.testzip() is None, path.name
        native_listener_class = any(b'Lcom/vito/ifintract/BankNotificationListener;' in archive.read(n)
                                    for n in archive.namelist() if n.endswith('.dex'))
    assert post == listener == native_listener_class == (not basic), path.name
    assert "package: name='" + expected + "'" in badging.stdout, path.name
    assert "application-label:'" + expected_label + "'" in badging.stdout, path.name
    results.append({'file': path.name, 'package': expected, 'label': expected_label,
                    'post_notifications': post, 'notification_listener_service': listener,
                    'native_listener_class': native_listener_class,
                    'signature_valid': True, 'zip_valid': True})
Path(args.output).write_text(json.dumps(results, indent=2))
print(f'{len(results)} APKs passed manifest, native class, identity, signature and ZIP checks.')
