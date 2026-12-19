#!/bin/sh
set -eu
output=$(mktemp -d)
swiftc -module-cache-path "$output/module-cache" -parse-as-library Dashboard/WorkoutSidebar.swift Dashboard/MacroFactorExport.swift tests/CheckMacroFactorExport.swift -o "$output/check-macrofactor-export"
"$output/check-macrofactor-export"
echo "Synthetic export guards in $output"
