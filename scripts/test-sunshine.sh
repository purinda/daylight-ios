#!/bin/bash
# Exercise the iOS client against a real Sunshine server on this LAN.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
usage() {
    echo "Usage: $0 bonjour|probe|pair|check|expire HOST" >&2
    echo "       $0 stream|input HOST [720p|1080p|1440p|2160p] [--host-audio-disabled|--expect-audio-signal]" >&2
    exit 2
}
unset TEST_RUNNER_DAYLIGHT_SUNSHINE_AUDIO
case "${!#}" in
    --host-audio-disabled|--expect-audio-signal)
        [[ "$1" == stream || "$1" == input ]] || usage
        export TEST_RUNNER_DAYLIGHT_SUNSHINE_AUDIO="${!#}"
        set -- "${@:1:$#-1}"
        ;;
esac
[[ $# -ge 2 && $# -le 3 && "${2:-}" =~ ^[A-Za-z0-9][A-Za-z0-9.-]*$ ]] || usage
if [[ $# == 3 ]]; then
    [[ "$1" == stream || "$1" == input ]] || usage
    [[ "$3" =~ ^(720p|1080p|1440p|2160p)$ ]] || usage
fi
export TEST_RUNNER_DAYLIGHT_SUNSHINE_HOST="$2"
unset TEST_RUNNER_DAYLIGHT_SUNSHINE_PROBE TEST_RUNNER_DAYLIGHT_SUNSHINE_PAIR_DIR
unset TEST_RUNNER_DAYLIGHT_SUNSHINE_STREAM TEST_RUNNER_DAYLIGHT_SUNSHINE_INPUT
case "$1" in
    bonjour|probe|expire) export TEST_RUNNER_DAYLIGHT_SUNSHINE_PROBE="$1" ;;
    pair)
        # The PIN is for a person at this terminal, never an Xcode build setting.
        mkdir -p build
        dir=$(mktemp -d "$(pwd -P)/build/sunshine.XXXXXXXX")
        export TEST_RUNNER_DAYLIGHT_SUNSHINE_PAIR_DIR="$dir"
        (
            while [[ -d "$dir" ]]; do
                if [[ -s "$dir/pin" ]]; then
                    printf 'Enter %s on Sunshine’s PIN page for Daylight iOS Test.\n' "$(cat "$dir/pin")" >&2
                    break
                fi
                sleep 0.25
            done
        ) &
        reader=$!
        trap 'rm -f "$dir/pin"; rmdir "$dir"; wait "$reader" || true' EXIT
        ;;
    check) ;;
    stream|input)
        export TEST_RUNNER_DAYLIGHT_SUNSHINE_STREAM="${3:-1080p}"
        if [[ "$1" == input ]]; then export TEST_RUNNER_DAYLIGHT_SUNSHINE_INPUT=1; fi
        ;;
    *) usage ;;
esac
xcodebuild test -project Daylight.xcodeproj -scheme Daylight \
    -destination "platform=iOS Simulator,name=${DAYLIGHT_SIMULATOR:-iPhone 18 Pro}" \
    -parallel-testing-enabled NO -disableAutomaticPackageResolution \
    -only-testing:DaylightTests/RealSunshineTests
