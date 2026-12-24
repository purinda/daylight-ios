#!/bin/bash
# Exercise the two real apps' connection code on an existing simulator.
# All network traffic and pasteboards in this fixture are isolated.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
host="$(cd "$root/../daylight" && pwd -P)"
cd "$root"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
bundle="$host/.build/daylight-host-swift/debug/DaylightHostingTests.xctest"
if [[ ! -d "$bundle" ]]; then
    echo "Build the DaylightHostingTests bundle in $host first. See README.md." >&2
    exit 1
fi
simulator="${DAYLIGHT_SIMULATOR:-iPhone 18 Pro}"
mkdir -p "$root/build"
meeting="$(mktemp -d "$root/build/interop.XXXXXXXX")"
cleanup() {
    touch "$meeting/done"
    if [[ -n "${server:-}" ]]; then wait "$server" || true; fi
    for file in invitation acceptance pin host.json input media.json picture.png From-iOS.bin \
                Received/From-Mac.bin Mac-fixtures/From-Mac.bin Mac-fixtures/Daylight/From-iOS.bin \
                sharing-received sharing-sent done; do
        if [[ -f "$meeting/$file" ]]; then unlink "$meeting/$file"; fi
    done
    for entry in Received Mac-fixtures/Daylight Mac-fixtures; do
        if [[ -d "$meeting/$entry" ]]; then rmdir "$meeting/$entry"; fi
    done
    rmdir "$meeting"
}
trap cleanup EXIT
case "${1:-internet}" in
    internet) internet=1 ;;
    lan) internet=0 ;;
    *) echo "Usage: $0 [lan|internet]" >&2; exit 2 ;;
esac
DAYLIGHT_OTHER_CLIENT="$meeting" DAYLIGHT_OTHER_CLIENT_SECONDS=180 \
DAYLIGHT_OTHER_CLIENT_SHARING=1 DAYLIGHT_OTHER_CLIENT_INTERNET="$internet" \
    xcrun xctest -XCTest DaylightHostingTests.OtherClientTests "$bundle" &
server=$!
for ((i=0; i<200; i++)); do
    if [[ -s "$meeting/host.json" ]]; then break; fi
    kill -0 "$server"
    sleep 0.1
done
test -s "$meeting/host.json"
TEST_RUNNER_DAYLIGHT_OTHER_CLIENT="$meeting" TEST_RUNNER_DAYLIGHT_OTHER_CLIENT_SHARING=1 \
TEST_RUNNER_DAYLIGHT_OTHER_CLIENT_INTERNET="$internet" \
    xcodebuild test -project Daylight.xcodeproj -scheme Daylight \
    -destination "platform=iOS Simulator,name=$simulator" -parallel-testing-enabled NO \
    -maximum-concurrent-test-simulator-destinations 1 -disableAutomaticPackageResolution \
    -only-testing:DaylightTests/RealHostConnectionTests
wait "$server"
server=""
test -s "$meeting/picture.png"
test -f "$meeting/sharing-received"
test -f "$meeting/sharing-sent"
if [[ "$internet" == 1 ]]; then test -s "$meeting/acceptance"; fi
cat "$meeting/media.json"
echo
