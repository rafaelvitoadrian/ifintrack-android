"""Check the resolved Flutter and Android runtime packages with OSV."""
import json
import subprocess
import sys
from pathlib import Path
from urllib.request import Request, urlopen

runtime = json.loads(Path(sys.argv[1]).read_text())
dart = json.loads(subprocess.check_output(['dart', 'pub', 'deps', '--json']))
queries = []
for ecosystem, packages in [('Maven', runtime), ('Pub', dart['packages'])]:
    for package in packages:
        if ecosystem == 'Pub' and package.get('source') != 'hosted':
            continue
        queries.append({'package': {'name': package['name'], 'ecosystem': ecosystem},
                        'version': package['version']})
if not runtime or not any(q['package']['ecosystem'] == 'Pub' for q in queries):
    raise SystemExit('Incomplete dependency inventory')
request = Request('https://api.osv.dev/v1/querybatch',
                  data=json.dumps({'queries': queries}).encode(),
                  headers={'Content-Type': 'application/json'})
with urlopen(request, timeout=60) as response:
    results = json.load(response)['results']
findings = 0
for query, result in zip(queries, results, strict=True):
    for advisory in result.get('vulns', []):
        print(query['package']['name'], query['version'], advisory['id'])
        findings += 1
print(f'OSV matched {findings} advisories across {len(queries)} package versions.')
sys.exit(bool(findings))
