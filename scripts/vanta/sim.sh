#!/bin/bash
# GitHub-hosted arm64 Mac only. Deliberately make a new device: no owner data.
set -euo pipefail
[[ "${GITHUB_ACTIONS:-}" == true && "$(uname -m)" == arm64 ]]
test -s deps/libs/iphonesimulator/libish_emu.a
mkdir -p evidence
cp src/ios/Configs/ProviderCustomization.xcconfig.example src/ios/Configs/ProviderCustomization.xcconfig
xcrun simctl list devices available -j > "$RUNNER_TEMP/devices.json"
if ! python3 scripts/vanta/device.py "$RUNNER_TEMP/devices.json" > "$RUNNER_TEMP/selection"; then
    xcodebuild -downloadPlatform iOS
    xcrun simctl list devices available -j > "$RUNNER_TEMP/devices.json"
    python3 scripts/vanta/device.py "$RUNNER_TEMP/devices.json" > "$RUNNER_TEMP/selection"
fi
read -r runtime device < "$RUNNER_TEMP/selection"
id=$(xcrun simctl create "Vanta-${GITHUB_RUN_ID}-${GITHUB_RUN_ATTEMPT}" "$device" "$runtime")
echo "$id $runtime $device $GITHUB_SHA" | tee evidence/build.txt
apps="$HOME/Library/Developer/CoreSimulator/Devices/$id/data/Containers/Data/Application"
collect() {
    [ -z "${sampler_pid:-}" ] || kill "$sampler_pid" 2>/dev/null || true
    [ -s evidence/sample-long.txt ] || echo "::warning::VANTA sample missing"
    if [[ -d Vanta.xcresult ]]; then
        xcrun xcresulttool get test-results tests --path Vanta.xcresult > evidence/tests.json || touch evidence/export-failed
        xcrun xcresulttool export attachments --path Vanta.xcresult --output-path evidence/images || touch evidence/export-failed
    fi
    cp "$apps"/*/Documents/scroll-*.json evidence/ 2>/dev/null || true
    xcrun simctl spawn "$id" log show --last 1h --style compact --info --debug --predicate 'eventMessage CONTAINS "VANTA_NAVRIM"' > evidence/navrim.log 2>&1 || true
    xcrun simctl spawn "$id" log show --last 1h --style compact --info --debug --predicate 'process == "Minis"' 2>&1 | tail -n 4000 > evidence/app.log || true
    xcrun simctl spawn "$id" log show --last 1h --style compact --info --debug --predicate 'eventMessage CONTAINS "[ScrollStall]" OR eventMessage CONTAINS "[ScrollDecel]" OR eventMessage CONTAINS "VANTA_LONG"' > evidence/scroll.log 2>&1 || true
    n=$(grep -cE '\[Scroll(Stall|Decel)\] \[(DEBUG|INFO|WARN)\]' evidence/scroll.log || true)
    echo "scroll log lines: $n"
    if [[ "$n" == 0 ]]; then echo '::warning::VANTA scroll log is empty'; fi
    stamp='[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9:]{8}\.[0-9]{3}'
    b=$(grep -m1 -oE "VANTA_LONG begin $stamp" evidence/test.log 2>/dev/null | cut -d' ' -f3,4 || true)
    e=$(grep -m1 -oE "VANTA_LONG end $stamp" evidence/test.log 2>/dev/null | cut -d' ' -f3,4 || true)
    m=$(awk -v b="$b" -v e="$e" 'b != "" && e != "" && /\[Scroll(Stall|Decel)\] \[/ { t = $1 " " $2; if (t >= b && t <= e) c++ } END { print c + 0 }' evidence/scroll.log || true)
    echo "long chat scroll log lines: $m"
    if [[ "$m" == 0 ]]; then echo '::warning::VANTA long chat scroll log is empty'; fi
    if ! grep -qE 'VANTA_FPS page=long off=none FPS:[1-9]' evidence/test.log 2>/dev/null; then echo '::warning::VANTA long chat FPS missing'; fi
    xcrun simctl io "$id" screenshot evidence/end.png || true
    xcrun simctl shutdown "$id" || true
    xcrun simctl delete "$id" || true
}
trap collect EXIT
xcrun simctl boot "$id"
xcrun simctl bootstatus "$id" -b
sample_long() {
    for _ in $(seq 1 2400); do
        if grep -qE 'VANTA_LONG begin [0-9]{4}-' evidence/test.log 2>/dev/null; then
            sleep 5
            pid=$(pgrep -n -x Minis || true)
            echo "sample pid=$pid"
            [ -z "$pid" ] || sample "$pid" 10 -file evidence/sample-long.txt || true
            return 0
        fi
        sleep 2
    done
}
sample_long > evidence/sampler.log 2>&1 &
sampler_pid=$!
# -only-testing filters test cases but still compiles all scheme test bundles.
xcodebuild test -scheme VantaUI -project src/ios/Minis.xcodeproj -configuration Debug SWIFT_OPTIMIZATION_LEVEL=-O \
    -destination "platform=iOS Simulator,id=$id" -derivedDataPath build-ui \
    -only-testing:MinisUITests/VantaJourneyTests/testHomeSettingsChat \
    -parallel-testing-enabled NO -resultBundlePath Vanta.xcresult \
    CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO DEVELOPMENT_TEAM= \
    2>&1 | tee evidence/test.log
# xcodebuild can exit zero after selecting no tests. Require a positive test receipt.
python3 - <<'PY'
import re
from pathlib import Path
log=Path('evidence/test.log').read_text(errors='replace')
if not re.search(r"Test [Cc]ase .*testHomeSettingsChat.*passed",log):
    raise RuntimeError('VantaJourney did not pass or was not selected')
PY
db=$(ls "$apps"/*/Library/MinisChat/minis.db)
container=${db%/Library/MinisChat/minis.db}
python3 - "$container" <<'PY'
from pathlib import Path
import sqlite3, sys
p=Path(sys.argv[1])/'Library/MinisChat/minis.db'
with sqlite3.connect(p.as_uri()+'?mode=ro',uri=True) as db:
    rows=db.execute('SELECT s.title,count(m.id) FROM sessions s LEFT JOIN messages m ON s.id=m.session_id GROUP BY s.id ORDER BY s.title').fetchall()
    if rows != [('V6 Cards', 4), ('V6 Long', 60), ('V6 Plain', 2)]:
        raise RuntimeError(f'fixture missing, duplicated or follow-up sent: {rows}')
    print('PASS prefill only; 3 sessions, 4, 60 and 2 stored messages')
PY
collect
trap - EXIT
test ! -e evidence/export-failed
python3 scripts/vanta/images.py evidence/images
python3 - <<'PY'
import json,sys
for n in ('none','all','long'):
    name=f'scroll-{n}.json'
    try:
        d=json.load(open('evidence/'+name))
    except (OSError,ValueError) as e:
        sys.exit(f'::error::VANTA {name} unreadable: {e}')
    ev=d['events']
    t=[x['t'] for x in ev if x['kind']=='scrollCost' and x['pos']=='drag']
    if not t:
        sys.exit(f'::error::VANTA {name} has no drag scrollCost')
    kinds={x['kind'] for x in ev if min(t)<=x['t']<=max(t)}
    if 'lafe' not in kinds:
        sys.exit(f'::error::VANTA {name} has no lafe while scrolling')
    if 'silkpaint' not in kinds:
        if n!='all':
            sys.exit(f'::error::VANTA {name} has no silkpaint while scrolling')
        print(f'::warning::VANTA {name} has no silkpaint')
    if d['total']>d['count']:
        print(f'::warning::VANTA {name} ring overflow {d["total"]-d["count"]}')
PY
