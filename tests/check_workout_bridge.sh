#!/bin/sh
set -eu
output=$(mktemp -d)
swiftc -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker tests/Background.plist \
    -parse-as-library Dashboard/History.swift Dashboard/HistoryEngine.swift Dashboard/WorkoutDiscovery.swift Dashboard/WorkoutBridge.swift \
    Dashboard/WorkoutSidebar.swift Dashboard/MacroFactorExport.swift Dashboard/WorkoutExport.swift tests/CheckWorkoutDiscovery.swift tests/CheckWorkoutBridge.swift -o "$output/check-workout-bridge"
"$output/check-workout-bridge" "$output"
echo "Synthetic Workout Bridge layouts in $output"
