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
collect() {
    if [[ -d Vanta.xcresult ]]; then
        xcrun xcresulttool get test-results tests --path Vanta.xcresult > evidence/tests.json || touch evidence/export-failed
        xcrun xcresulttool export attachments --path Vanta.xcresult --output-path evidence/images || touch evidence/export-failed
    fi
    xcrun simctl spawn "$id" log show --last 1h --style compact --predicate 'eventMessage CONTAINS "VANTA_NAVRIM"' > evidence/navrim.log 2>&1 || true
    xcrun simctl io "$id" screenshot evidence/end.png || true
    xcrun simctl shutdown "$id" || true
    xcrun simctl delete "$id" || true
}
trap collect EXIT
xcrun simctl boot "$id"
xcrun simctl bootstatus "$id" -b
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
container=$(xcrun simctl get_app_container "$id" com.openminis.app data)
python3 - "$container" <<'PY'
from pathlib import Path
import sqlite3, sys
p=Path(sys.argv[1])/'Library/MinisChat/minis.db'
with sqlite3.connect(p.as_uri()+'?mode=ro',uri=True) as db:
    rows=db.execute('SELECT s.title,count(m.id) FROM sessions s LEFT JOIN messages m ON s.id=m.session_id GROUP BY s.id ORDER BY s.title').fetchall()
    if rows != [('V6 Cards', 4), ('V6 Plain', 2)]:
        raise RuntimeError('fixture missing, duplicated or follow-up sent')
    print('PASS prefill only; 2 sessions, 4 and 2 stored messages')
PY
collect
trap - EXIT
test ! -e evidence/export-failed
python3 scripts/vanta/images.py evidence/images
