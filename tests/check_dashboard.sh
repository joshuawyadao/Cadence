#!/bin/sh
# The default Mac check must never activate the app or display its panels.
set -eu
output=$(mktemp -d "${TMPDIR:-/tmp}/CadenceCheck.XXXXXX")
python3 -B -m tests.dashboard_fixtures "$output"
mode=${1:---offscreen}
set -- Dashboard/History.swift Dashboard/SourceFreshness.swift Dashboard/SourceStatusView.swift \
    Dashboard/CadenceBrand.swift Dashboard/Anatomy.swift Dashboard/DashboardView.swift \
    Dashboard/WeeklyTakeaway.swift Dashboard/WeeklyRecapSheet.swift Dashboard/CalendarReviews.swift Dashboard/WeekMarkers.swift Dashboard/CardSettings.swift \
    Dashboard/MetricTarget.swift Dashboard/TrendCard.swift Dashboard/StrengthSection.swift
case "$mode" in
    --iphone) exec sh tests/check_recap_ios.sh "$output" "$@" ;;
    --offscreen) set -- -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker tests/Background.plist "$@" ;;
    --foreground) set -- -D FOREGROUND_CHECKS "$@" ;;
    *) echo "Use --offscreen, --foreground or --iphone" >&2; exit 2 ;;
esac
swiftc "$@" tests/CheckDashboard.swift tests/CheckSourceFreshness.swift tests/CheckWeeklyRecap.swift tests/CheckCalendarReviews.swift \
    -o "$output/check"
"$output/check" "$output/fixture.json" "$output"
echo "Synthetic layouts and check executable in $output"
