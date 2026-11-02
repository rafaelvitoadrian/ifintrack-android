"""Local APK inventory/integrity checks, not an antivirus or malware verdict."""
import hashlib
import json
import struct
import sys
import zipfile
from pathlib import Path


def inspect(path):
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        libraries = []
        for name in names:
            if not name.endswith('.so'):
                continue
            data = archive.read(name)
            alignment = []
            if data[:5] == b'\x7fELF\x02':
                offset = struct.unpack_from('<Q', data, 32)[0]
                size, count = struct.unpack_from('<HH', data, 54)
                alignment = [struct.unpack_from('<Q', data, offset + i * size + 48)[0]
                             for i in range(count)
                             if struct.unpack_from('<I', data, offset + i * size)[0] == 1]
            libraries.append({'path': name, 'sha256': hashlib.sha256(data).hexdigest(),
                              'load_alignment': alignment})
        return {'file': path.name, 'bytes': path.stat().st_size,
                'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
                'zip_crc_error': archive.testzip(), 'native_libraries': libraries,
                'dex_files': [n for n in names if n.endswith('.dex')],
                'embedded_installers_or_scripts': [n for n in names if
                    n.lower().endswith(('.apk', '.jar', '.exe', '.dll', '.sh', '.bat', '.ps1'))],
                'credential_named_entries': [n for n in names if
                    any(s in n.lower() for s in ('.env', '.secrets/', 'keystore.properties', '.jks'))],
                'limitation': 'Inventory only; absence of these indicators does not establish absence of malware.'}


if __name__ == '__main__':
    print(json.dumps([inspect(Path(p)) for p in sys.argv[1:]], indent=2))
