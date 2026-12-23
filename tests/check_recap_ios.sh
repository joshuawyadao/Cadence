#!/bin/sh
# Called by check_dashboard.sh --iphone with a fresh temporary folder and view sources.
set -eu
output=$1
shift
app="$output/RecapChecks.app"
bundle=local.cadence.RecapChecks
mkdir "$app" "$output/devices"
cp "$output/fixture.json" "$app/"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.cadence.RecapChecks</string>
<key>CFBundleExecutable</key><string>RecapChecks</string>
<key>CFBundleName</key><string>RecapChecks</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>MinimumOSVersion</key><string>17.0</string>
<key>UILaunchScreen</key><dict/>
<key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
</dict></plist>
PLIST
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
xcrun --sdk iphonesimulator swiftc -sdk "$sdk" -target "$(uname -m)-apple-ios17.0-simulator" \
    "$@" Dashboard/HealthSync.swift Dashboard/HealthTransfer.swift Dashboard/PeerTransport.swift \
    Dashboard/SyncLink.swift Dashboard/HealthKitReader.swift tests/CheckRecapIOS.swift -o "$app/RecapChecks"
codesign --force --sign - "$app"

# Always address the new device by ID within a private device set. Never open Simulator.app.
sim() { xcrun simctl --set "$output/devices" "$@"; }
device=$(sim create "Cadence recap test" com.apple.CoreSimulator.SimDeviceType.iPhone-16e ${CADENCE_IOS_RUNTIME:+"$CADENCE_IOS_RUNTIME"})
cleanup() {
    sim shutdown "$device" >/dev/null 2>&1 || true
    sim delete "$device"
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP
sim bootstatus "$device" -b > "$output/boot.log"
sim install "$device" "$app"
home=$(sim get_app_container "$device" "$bundle" data)

check() {
    name=$1
    shift
    # UI preference changes can reset accessibility. Enable the tree after each change.
    sim spawn "$device" defaults write com.apple.Accessibility AccessibilityEnabled -bool YES
    sim launch "$device" "$bundle" -AppleLanguages '(en)' -AppleLocale en_US "$@"
    result="$home/Documents/$name"
    for attempt in $(seq 1 45); do
        if [ -f "$result" ]; then
            if [ "$(cat "$result")" != PASS ]; then
                cat "$result" >&2
                exit 1
            fi
            echo "Verified $name recap controls, evidence, layout and accessibility."
            return
        fi
        sleep 1
    done
    echo "No result from the $name recap check" >&2
    exit 1
}

sim ui "$device" appearance light
sim ui "$device" content_size large
sim ui "$device" increase_contrast disabled
check initial
sim terminate "$device" "$bundle"
sim ui "$device" appearance dark
sim ui "$device" content_size accessibility-extra-extra-extra-large
sim ui "$device" increase_contrast enabled
check offline --offline
