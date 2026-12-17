#!/bin/sh
set -eu
output=$(mktemp -d)
swiftc -parse-as-library Dashboard/History.swift Dashboard/HistoryEngine.swift Dashboard/WorkoutBridge.swift \
    tests/CheckWorkoutBridge.swift -o "$output/check-workout-bridge"
"$output/check-workout-bridge" "$output"
echo "Synthetic Workout Bridge layouts in $output"
