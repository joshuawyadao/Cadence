#!/bin/sh
# Xcode macOS build phase. Copy only reviewed program files into the app.
set -eu
history_root="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/History"
mkdir -p "${history_root}/saturday" "${history_root}/docs"
for name in __init__ __main__ app_sync dashboard healthkit render review store strength; do
    cp "${SRCROOT}/saturday/${name}.py" "${history_root}/saturday/${name}.py"
done
cp "${SRCROOT}/saturday/review.css" "${history_root}/saturday/review.css"
cp "${SRCROOT}/docs/sunrise.svg" "${history_root}/docs/sunrise.svg"
