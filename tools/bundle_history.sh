#!/bin/sh
# Xcode macOS build phase. Copy only reviewed program files into the app.
set -eu
history_root="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/History"
mkdir -p "${history_root}/cadence/_bridge" "${history_root}/docs"
for name in __init__ __main__ app_sync bridge_sync bridge_workspace calendar_reviews dashboard healthkit render review store strength workout_export; do
    cp "${SRCROOT}/cadence/${name}.py" "${history_root}/cadence/${name}.py"
done
for name in __init__.py importers.py models.py ooxml.py LICENSE; do
    cp "${SRCROOT}/cadence/_bridge/${name}" "${history_root}/cadence/_bridge/${name}"
done
cp "${SRCROOT}/cadence/review.css" "${history_root}/cadence/review.css"
cp "${SRCROOT}/docs/sunrise.svg" "${history_root}/docs/sunrise.svg"
