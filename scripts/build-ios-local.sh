#!/bin/bash
set -euo pipefail
taskRoot="$(cd -- "$(dirname -- "$0")/.." && pwd)"
taskOutput="$taskRoot/output"
mkdir -p "$taskOutput"
command -v xcodebuild >/dev/null || { echo '需要在安装了 Xcode 的 Mac 上运行'; exit 1; }
command -v pod >/dev/null || { echo '请先安装 CocoaPods'; exit 1; }
cd "$taskRoot/ios"
pod install --deployment
cd "$taskRoot"
python3 ios/tests/webmotor/check.py | tee "$taskOutput/core-tests.log"
swiftc ios/MotoNav/ArrivalPolicy.swift ios/tests/arrival/main.swift -o "$taskOutput/arrival-test"
"$taskOutput/arrival-test"
swiftc ios/MotoNav/ArrivalPolicy.swift ios/MotoNav/NaviSessionCallbacks.swift ios/tests/arrival-relay/SDKStubs.swift ios/tests/arrival-relay/main.swift -o "$taskOutput/relay-test"
"$taskOutput/relay-test"
swiftc -O ios/MotoNav/MapGeo.swift ios/MotoNav/RasterProcessing.swift ios/MotoNav/MapStyles.swift ios/tests/four-styles/main.swift -o "$taskOutput/styles-test"
"$taskOutput/styles-test"
swiftc -O ios/tests/ride-journal/RideJournalTest.swift -o "$taskOutput/ride-journal-test"
"$taskOutput/ride-journal-test"
bash "$taskRoot/scripts/build-ios-ipa.sh" "$@"
