"""Read-only backend contract checks; persists aggregates, never tokens or raw records."""
import collections
import datetime as dt
import decimal
import json
import os
from pathlib import Path
import time
import urllib.error
import urllib.parse
import urllib.request

HOST = os.environ.get('IFINTRACK_TEST_HOST', 'http://192.168.100.210:9091').rstrip('/')
OUT = Path(os.environ.get('IFINTRACK_TEST_OUT', 'dist/qa/backend-9091'))
OUT.mkdir(parents=True, exist_ok=True)
checks, findings, account_results = [], [], []
token = None
sensitive_counts = collections.Counter()


def sensitive(value):
    if isinstance(value, dict):
        for key, item in value.items():
            if key.lower() in {'password', 'pwd', 'pwdhash', 'salt', 'passwordhash'} and item not in (None, ''):
                sensitive_counts[key] += 1
            sensitive(item)
    elif isinstance(value, list):
        for item in value:
            sensitive(item)


def fetch(label, path, auth=True, form=None, expected=(200,)):
    headers = {'Accept': 'application/json'}
    if auth and token:
        headers['Authorization'] = 'Bearer ' + token
    body = urllib.parse.urlencode(form).encode() if form else None
    if form:
        headers['Content-Type'] = 'application/x-www-form-urlencoded'
    started = time.perf_counter()
    value, error, size, content_type = None, None, 0, ''
    try:
        request = urllib.request.Request(HOST + path, headers=headers, data=body)
        with urllib.request.urlopen(request, timeout=30) as response:
            status = response.status
            raw = response.read()
            size = len(raw)
            content_type = response.headers.get('Content-Type', '')
            try:
                value = json.loads(raw.decode('utf-8'))
            except (ValueError, UnicodeError):
                error = 'Response is not valid UTF-8 JSON'
    except urllib.error.HTTPError as exc:
        status = exc.code
        # Do not retain error bodies: they may include records or authentication details.
    except (urllib.error.URLError, TimeoutError, OSError) as exc:
        status, error = 0, type(exc).__name__
    elapsed = round((time.perf_counter() - started) * 1000)
    passed = status in expected and not error
    checks.append({'test': label, 'path': path, 'status': status, 'ms': elapsed,
                   'bytes': size, 'content_type': content_type, 'pass': passed, 'error': error})
    print(f'{label}: HTTP {status}, {elapsed} ms, {"PASS" if passed else "FAIL"}', flush=True)
    if auth and value is not None and form is None:
        sensitive(value)
    return status, value


def rows(value):
    if isinstance(value, dict):
        value = value.get('data', value.get('content'))
    return value if isinstance(value, list) else None


def record(value):
    if isinstance(value, dict) and 'data' in value:
        value = value['data']
    return value if isinstance(value, dict) else None


def ident(value):
    for candidate in [value.get('id'), value.get('ident'), (value.get('lifecycleEntity') or {}).get('identEntity')]:
        try:
            if int(candidate) > 0:
                return int(candidate)
        except (TypeError, ValueError):
            pass
    return None


def number(value):
    try:
        return decimal.Decimal(str(value))
    except decimal.InvalidOperation:
        return None


def active(value):
    return str(value.get('activationStatus') or 'Active').lower() == 'active'


permissions = {}
started_at = dt.datetime.now(dt.timezone(dt.timedelta(hours=7))).isoformat(timespec='seconds')
status, login = fetch('Login v2', '/api/v1/user/loginv2', auth=False,
                     form={'email': os.environ['IFINTRACK_TEST_USER'], 'password': os.environ['IFINTRACK_TEST_PASSWORD']})
if status == 200:
    token = (record(login) or {}).get('token')
    if not token:
        findings.append('Login HTTP 200 tetapi token tidak ditemukan pada kontrak respons.')
if token:
    status, profiles = fetch('Authorized permission profiles', '/api/v2/user/fetchAuthorizedPermissionProfiles')
    profile_rows = rows(profiles)
    if profile_rows is None:
        findings.append('Bentuk respons permission bukan array/data array.')
    for profile in profile_rows or []:
        if not active(profile):
            continue
        for role in profile.get('userRoles') or []:
            if not active(role):
                continue
            for entry in role.get('userRoleFunctions') or []:
                function, level = entry.get('function') or {}, entry.get('accessLevel') or {}
                name = str(function.get('functionName') or '').strip().lower()
                rank = {'view': 1, 'initiate': 2, 'approve': 3}.get(str(level.get('accessLevelName')).lower(), 0)
                if not rank:
                    rank = {2: 1, 3: 2, 4: 3}.get(level.get('identAccessLevel', level.get('ident')), 0)
                if name:
                    permissions[name] = max(permissions.get(name, 0), rank)
    fetch('Reject account list without token', '/api/v1/akunkeuangan', auth=False, expected=(401, 403))
    fetch('Reject permissions without token', '/api/v2/user/fetchAuthorizedPermissionProfiles', auth=False, expected=(401, 403))
    status, value = fetch('Account list', '/api/v1/akunkeuangan')
    accounts = rows(value)
    if accounts is None:
        findings.append('Bentuk respons daftar kantong bukan array/data array.')
    for index, account in enumerate(accounts or []):
        aid = ident(account)
        if not aid:
            findings.append(f'Kantong urutan {index + 1} tidak memiliki ID positif.')
            continue
        result = {'account_id': aid}
        # Account identifiers come exclusively from this authenticated account list.
        status, detail = fetch(f'Account {aid} detail', '/api/v1/akunkeuangan/' + str(aid))
        result['detail_id_matches'] = ident(record(detail) or {}) == aid
        query = urllib.parse.urlencode({'idAkun': aid})
        status, data = fetch(f'Account {aid} categories', '/api/v1/category/lists?' + query)
        categories = rows(data)
        status, data = fetch(f'Account {aid} transactions', '/api/v1/transaksikeuangan/lists?' + query)
        transactions = rows(data)
        result['category_count'] = len(categories) if categories is not None else None
        result['transaction_count'] = len(transactions) if transactions is not None else None
        result['category_directions'] = dict(collections.Counter(str(c.get('category_type')) for c in categories or []))
        by_category = {ident(c): c for c in categories or [] if ident(c)}
        anomalies = collections.Counter()
        dates, months = [], collections.Counter()
        totals = {1: decimal.Decimal(0), 2: decimal.Decimal(0)}
        for transaction in transactions or []:
            if not ident(transaction):
                anomalies['missing_id'] += 1
            direction = number(transaction.get('jenis'))
            amount = number(transaction.get('nominal'))
            if direction not in (1, 2):
                anomalies['invalid_direction'] += 1
            if amount is None:
                anomalies['invalid_amount'] += 1
            elif amount <= 0:
                anomalies['non_positive_amount'] += 1
            if amount is not None and direction in totals:
                totals[direction] += amount
            date = transaction.get('transactionDate')
            try:
                parsed = dt.datetime.fromisoformat(str(date).replace('Z', '+00:00'))
                dates.append(parsed.date().isoformat())
                months[parsed.strftime('%Y-%m')] += 1
            except (ValueError, TypeError):
                anomalies['invalid_date'] += 1
            category = transaction.get('category')
            if isinstance(category, dict):
                category = by_category.get(ident(category), category)
                if number(category.get('category_type')) not in (None, direction):
                    anomalies['category_direction_mismatch'] += 1
            else:
                anomalies['category_null_in_list'] += 1
        result.update({'anomalies': dict(anomalies), 'income': str(totals[1]), 'expense': str(totals[2]),
                       'net': str(totals[1] - totals[2]), 'first_date': min(dates) if dates else None,
                       'last_date': max(dates) if dates else None, 'transactions_per_month': dict(sorted(months.items()))})
        if categories:
            cid = ident(categories[0])
            if cid:
                status, cat_detail = fetch(f'Account {aid} category detail', '/api/v1/category/detail?' + urllib.parse.urlencode({'idAkun': aid, 'idC': cid}))
                result['category_detail_id_matches'] = ident(record(cat_detail) or {}) == cid
        if transactions:
            tid = ident(transactions[0])
            if tid:
                status, tx_detail = fetch(f'Account {aid} transaction detail', '/api/v1/transaksikeuangan/detail?' + urllib.parse.urlencode({'idAkun': aid, 'idTk': tid}))
                result['transaction_detail_id_matches'] = ident(record(tx_detail) or {}) == tid
                detailed = record(tx_detail) or {}
                cat = detailed.get('category')
                result['sample_detail_category_present'] = isinstance(cat, dict)
        account_results.append(result)
    if permissions.get('useraccount', 0) >= 1:
        status, users = fetch('Users list (authorized View)', '/api/v2/user')
        user_rows = rows(users)
        user_summary = {'count': len(user_rows) if user_rows is not None else None,
                        'missing_normalized_id': sum(not ident(u) for u in user_rows or []),
                        'missing_permission_profiles': sum(not isinstance(u.get('permissionProfiles'), list) for u in user_rows or [])}
    else:
        user_summary = {'skipped': 'No UserAccount View permission'}
else:
    findings.append('Uji endpoint terautentikasi tidak dijalankan karena login/token gagal.')
    user_summary = {'skipped': 'Login failed'}

if sensitive_counts:
    findings.append('Respons API terautentikasi memuat field autentikasi sensitif yang berisi nilai: ' + ', '.join(sorted(sensitive_counts)) + '. Nilainya tidak disimpan; backend sebaiknya memakai DTO tanpa field tersebut.')
for check in checks:
    if not check['pass']:
        findings.append(f"{check['test']}: HTTP {check['status']} (hasil tidak sesuai ekspektasi).")
    if check['bytes'] > 10_000_000:
        findings.append(f"{check['test']}: respons {check['bytes']:,} byte dalam {check['ms']} ms. Daftar besar perlu pagination/filter server dan batas ukuran respons untuk mobile.")
for item in account_results:
    for field in ['detail_id_matches', 'category_detail_id_matches', 'transaction_detail_id_matches']:
        if item.get(field) is False:
            findings.append(f"Kantong {item['account_id']}: {field}=false; periksa wrapper/ID respons.")
    if item['anomalies'].get('category_null_in_list'):
        findings.append(f"Kantong {item['account_id']}: {item['anomalies']['category_null_in_list']} transaksi memiliki category null pada respons list; nama kategori/pengecekan arah tidak dapat dipastikan dari list tersebut.")
    for anomaly in ['invalid_date', 'invalid_direction', 'invalid_amount', 'non_positive_amount', 'missing_id', 'category_direction_mismatch']:
        if item['anomalies'].get(anomaly):
            findings.append(f"Kantong {item['account_id']}: {anomaly} pada {item['anomalies'][anomaly]} transaksi.")

report = {'tested_at': started_at, 'host': HOST, 'username': os.environ['IFINTRACK_TEST_USER'],
          'scope': 'Read-only API contract and aggregate data checks; login POST only, no business writes',
          'checks': checks, 'permissions': permissions, 'accounts': account_results,
          'users_summary': user_summary, 'sensitive_field_counts': dict(sensitive_counts), 'findings': findings}
(OUT / 'results.json').write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')
passed = sum(c['pass'] for c in checks)
lines = [f'# Laporan backend 9091 — {started_at}', '', f'Server: `{HOST}`. Akun: `vito`.', '',
         f'**{passed}/{len(checks)} pemeriksaan HTTP sesuai ekspektasi.**', '',
         'Uji dilakukan melalui API yang digunakan aplikasi Flutter, dipetakan dengan graph lokal. Password, token, respons mentah, dan identitas user lain tidak disimpan. Tidak ada record bisnis dibuat, diubah, atau dihapus.', '',
         '## Endpoint dan waktu respons', '', '| Pemeriksaan | HTTP | Waktu (ms) | Hasil |', '|---|---:|---:|---|']
for c in checks:
    lines.append(f"| {c['test']} | {c['status']} | {c['ms']} | {'LULUS' if c['pass'] else 'GAGAL'} |")
lines += ['', 'Waktu di atas adalah satu pengukuran per request pada sesi ini; bukan benchmark beban atau jaminan kecepatan.', '',
          '## Permission efektif', '', '| Fungsi | Level |', '|---|---|']
for name, rank in sorted(permissions.items()):
    if name not in {'akunkeuangan', 'category', 'transaction', 'useraccount', 'systemproperties', 'ai chatbot', 'api logging'}:
        continue
    lines.append(f"| {name} | { {0:'Tidak ada',1:'View',2:'Initiate',3:'Approve'}.get(rank, rank)} |")
lines += ['', 'Level dihitung dari profil/role aktif, memakai hierarki View < Initiate < Approve yang sama dengan aplikasi.', '',
          '## Data kantong', '', '| ID kantong | Kategori | Transaksi | Awal tanggal | Akhir tanggal |', '|---|---:|---:|---|---|']
for a in account_results:
    lines.append(f"| {a['account_id']} | {a['category_count']} | {a['transaction_count']} | {a['first_date']} | {a['last_date']} |")
lines += ['', 'Jumlah per bulan, agregat nominal, kecocokan ID detail, distribusi jenis kategori, dan anomali tersedia pada `results.json`.', '',
          '## Temuan', '']
lines += (['- ' + finding for finding in findings] or ['- Tidak ada temuan pada pemeriksaan yang dijalankan.'])
lines += ['', '## Batas pengujian', '',
          '- Uji ini memeriksa backend melalui HTTP; bukan sesi uji UI BlueStacks baru.',
          '- Aksi create/update/delete, pergantian password, dan uji lintas user tidak dijalankan.',
          '- Penolakan tanpa token diperiksa pada dua endpoint baca; ini tidak membuktikan seluruh aturan otorisasi backend.',
          '- Label kategori tidak digunakan untuk menebak arah transaksi; angka jenis dari API menjadi acuan.',
          '- Data mencerminkan kondisi server pada waktu pengujian dan dapat berubah sesudahnya.']
(OUT / 'REPORT.md').write_text('\n'.join(lines) + '\n', encoding='utf-8')
print(f'Report saved: {OUT / "REPORT.md"}', flush=True)
