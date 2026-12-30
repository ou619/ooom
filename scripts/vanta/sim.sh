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
tags=(a1 b1 b2 a2)
wait_sampler() {
    if [ -n "${sampler_pid:-}" ] && kill -0 "$sampler_pid" 2>/dev/null; then
        for _ in $(seq 1 60); do kill -0 "$sampler_pid" 2>/dev/null || break; sleep 1; done
        kill "$sampler_pid" 2>/dev/null || true
    fi
}
collect() {
    wait_sampler
    for t in "${tags[@]}"; do
        [ -s "evidence/sample-$t.txt" ] || echo "::warning::VANTA sample $t missing"
    done
    if [[ -d Vanta.xcresult ]]; then
        xcrun xcresulttool get test-results tests --path Vanta.xcresult > evidence/tests.json || touch evidence/export-failed
        xcrun xcresulttool export attachments --path Vanta.xcresult --output-path evidence/images || touch evidence/export-failed
    fi
    cp "$apps"/*/Documents/scroll-*.json evidence/ 2>/dev/null || true
    xcrun simctl spawn "$id" log show --last 1h --style compact --info --debug --predicate 'eventMessage CONTAINS "VANTA_NAVRIM"' > evidence/navrim.log 2>&1 || true
    xcrun simctl spawn "$id" log show --last 1h --style compact --info --debug --predicate 'process == "Minis"' 2>&1 | tail -n 4000 > evidence/app.log || true
    xcrun simctl spawn "$id" log show --last 1h --style compact --info --debug --predicate 'eventMessage CONTAINS "[ScrollStall]" OR eventMessage CONTAINS "[ScrollDecel]" OR eventMessage CONTAINS "VANTA_AB_"' > evidence/scroll.log 2>&1 || true
    n=$(grep -cE '\[Scroll(Stall|Decel)\] \[(DEBUG|INFO|WARN)\]' evidence/scroll.log || true)
    echo "scroll log lines: $n"
    if [[ "$n" == 0 ]]; then echo '::warning::VANTA scroll log is empty'; fi
    for t in "${tags[@]}"; do
        grep -qE "VANTA_FPS page=$t off=none FPS:[1-9]" evidence/test.log 2>/dev/null || echo "::warning::VANTA FPS $t missing"
    done
    xcrun simctl io "$id" screenshot evidence/end.png || true
    xcrun simctl shutdown "$id" || true
    xcrun simctl delete "$id" || true
}
trap collect EXIT
xcrun simctl boot "$id"
xcrun simctl bootstatus "$id" -b
sample_pass() {
    for _ in $(seq 1 6000); do
        if grep -qE "$1 (skip|begin [0-9]{4}-)" evidence/test.log 2>/dev/null; then
            if grep -qE "$1 skip" evidence/test.log; then echo "$2 skipped"; return 0; fi
            sleep 3
            if grep -qE "$1 end [0-9]{4}-" evidence/test.log; then echo "$2 ended before sample"; return 0; fi
            pid=$(pgrep -n -x Minis || true)
            s=$(date +%s)
            echo "sample $2 pid=$pid start=$s"
            [ -z "$pid" ] || sample "$pid" 10 -file "evidence/sample-$2.txt" || true
            e=$(date +%s)
            echo "$2 $s $e" >> evidence/sample-window.txt
            echo "sample $2 done=$e"
            return 0
        fi
        if grep -qE "Test [Cc]ase '.*testHomeSettingsChat.*' (passed|failed)" evidence/test.log 2>/dev/null; then
            echo "$2 after tests ended"; return 0
        fi
        sleep 1
    done
    echo "$1 begin not seen"
}
sample_long() {
    for t in "${tags[@]}"; do sample_pass "VANTA_AB_$t" "$t"; done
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
from datetime import datetime
from pathlib import Path
import re, sys
log=Path('evidence/test.log').read_text(errors='replace')
win=Path('evidence/sample-window.txt')
win={l.split()[0]:(int(l.split()[1]),int(l.split()[2])) for l in win.read_text().splitlines()} if win.exists() else {}
def ts(t,kind):
    m=re.search(rf'VANTA_AB_{t} {kind} (\d{{4}}-\d\d-\d\d \d\d:\d\d:\d\d\.\d+ [+-]\d{{4}})',log)
    if not m:
        sys.exit(f'::error::VANTA {t} no {kind} stamp')
    return datetime.strptime(m.group(1),'%Y-%m-%d %H:%M:%S.%f %z').timestamp()
for t in ('a1','b1','b2','a2'):
    f=Path(f'evidence/sample-{t}.txt')
    if not f.is_file() or f.stat().st_size==0:
        sys.exit(f'::error::VANTA sample {t} missing')
    if t not in win:
        sys.exit(f'::error::VANTA sample {t} not taken')
    s,e=win[t]; b,en=ts(t,'begin'),ts(t,'end')
    if not (s>=b and e-s>=9 and s+10<=en):
        sys.exit(f'::error::VANTA sample {t} outside scroll: +{s-b:.1f}..+{e-b:.1f} of {en-b:.1f}s')
    print(f'sample {t} ok +{s-b:.1f}..+{e-b:.1f} in {en-b:.1f}s')
PY
python3 - <<'PY'
import json,sys
for n in ('a1','b1','b2','a2'):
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
        sys.exit(f'::error::VANTA {name} has no silkpaint while scrolling')
    if d['total']>d['count']:
        print(f'::warning::VANTA {name} ring overflow {d["total"]-d["count"]}')
PY
