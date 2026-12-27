"""Pick a compatible runtime+device TYPE, not an existing simulator's UDID."""
import json
import re
import sys

options = []
for runtime, devices in json.load(open(sys.argv[1]))['devices'].items():
    match = re.search(r'\.iOS-(\d+)-(\d+)', runtime)
    if not match:
        continue
    version = tuple(map(int, match.groups()))
    if version < (26, 2):
        continue
    for item in devices:
        model = item.get('deviceTypeIdentifier', '')
        if '.iPhone-' in model and item.get('isAvailable'):
            options.append((version, 'Pro-Max' in model, model, runtime))
if not options:
    sys.exit('No available iPhone simulator running iOS 26.2 or later')
_, _, model, runtime = max(options)
print(runtime, model)
