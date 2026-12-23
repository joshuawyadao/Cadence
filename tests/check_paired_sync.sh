#!/bin/sh
# Synthetic credentials and an isolated history. Never open the operator's Keychain or history.
set -eu
output=$(mktemp -d)
export SRCROOT="$PWD" TARGET_BUILD_DIR="$output" UNLOCALIZED_RESOURCES_FOLDER_PATH=Resources
sh tools/bundle_history.sh
python3 -B -m tests.dashboard_fixtures "$output"
swiftc Dashboard/PeerTransport.swift tests/CheckPeerTransport.swift -o "$output/check-transport"
"$output/check-transport"
swiftc -D SYNC_TESTING Dashboard/PeerTransport.swift Dashboard/SyncLink.swift Dashboard/MacSync.swift \
    Dashboard/HistoryEngine.swift Dashboard/HealthTransfer.swift Dashboard/History.swift \
    Dashboard/HealthSync.swift Dashboard/PhoneSync.swift Dashboard/HealthObservation.swift \
    tests/CheckPairedSync.swift -o "$output/check-pair"
"$output/check-pair" "$output/Resources" "$output"
