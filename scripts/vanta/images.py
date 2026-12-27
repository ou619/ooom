"""Match each XCTest screenshot name with a nonempty exported image."""
import json
from pathlib import Path
import sys

folder = Path(sys.argv[1]).resolve()
manifest = json.loads((folder / 'manifest.json').read_text())
required = {'home', 'settings', 'tools', 'providers', 'soul', 'plain', 'cards', 'prefill', 'return'}
found = {}
for case in manifest:
    for item in case.get('attachments', []):
        name = item.get('suggestedHumanReadableName', '') or item.get('name', '')
        file = (folder / item.get('exportedFileName', '')).resolve()
        if file.parent != folder or not file.is_file() or file.stat().st_size == 0:
            continue
        head = file.read_bytes()[:12]
        if not (head.startswith((b'\x89PNG\r\n\x1a\n', b'\xff\xd8\xff')) or head[4:8] == b'ftyp'):
            continue
        for key in required:
            if name == 'vanta-'+key or name.startswith(('vanta-'+key+'.', 'vanta-'+key+'_', 'vanta-'+key+' ')):
                found[key] = file.name
if required != found.keys() or len(set(found.values())) != len(required):
    sys.exit('Incomplete or duplicate evidence: ' + str(sorted(required - found.keys())))
print(json.dumps(found, sort_keys=True))
