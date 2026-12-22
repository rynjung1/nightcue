#!/usr/bin/env bash
# Create one iPhone simulator per workstream, NC-ws0 to NC-ws5, so test runs don't collide.
# Safe to run again: it only adds missing simulators and never deletes or changes one.
#
# Usage: scripts/make-simulators.sh
set -euo pipefail

runtime="com.apple.CoreSimulator.SimRuntime.iOS-26-5"
device_type="com.apple.CoreSimulator.SimDeviceType.iPhone-17"

if ! xcrun simctl list runtimes available -j |
    jq -e --arg id "$runtime" 'any(.runtimes[]; .identifier == $id)' >/dev/null; then
    echo "The iOS 26.5 simulator runtime is not installed (Xcode > Settings > Components)." >&2
    exit 1
fi

devices="$(xcrun simctl list devices -j)"

for number in 0 1 2 3 4 5; do
    name="NC-ws$number"
    # One line per simulator with this name: "ok <udid>" or "wrong <udid>".
    found="$(jq -r --arg name "$name" --arg runtime "$runtime" '
        .devices | to_entries[] | .key as $key | .value[] | select(.name == $name)
        | (if $key == $runtime and .isAvailable
              and (.deviceTypeIdentifier | contains(".iPhone-"))
           then "ok " else "wrong " end) + .udid' <<<"$devices")"

    case "$found" in
        "")
            udid="$(xcrun simctl create "$name" "$device_type" "$runtime")"
            echo "$name: created $udid"
            ;;
        *wrong* | *$'\n'*)
            echo "$name: expected one available iPhone on iOS 26.5, but found:" >&2
            echo "$found" >&2
            echo "Rename or remove it yourself, then run this again." >&2
            exit 1
            ;;
        *)
            echo "$name: exists ${found#ok }"
            ;;
    esac
done
