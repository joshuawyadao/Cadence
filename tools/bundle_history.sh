#!/bin/sh
# Xcode macOS build phase. Copy only reviewed program files into the app.
set -eu
history_root="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/History"
mkdir -p "${history_root}/cadence" "${history_root}/docs"
for name in __init__ __main__ app_sync dashboard healthkit render review store strength; do
    cp "${SRCROOT}/cadence/${name}.py" "${history_root}/cadence/${name}.py"
done
cp "${SRCROOT}/cadence/review.css" "${history_root}/cadence/review.css"
cp "${SRCROOT}/docs/sunrise.svg" "${history_root}/docs/sunrise.svg"
