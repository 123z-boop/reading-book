#!/bin/bash
set -euo pipefail
mkdir -p dist/screenshots
APP=build/simulator/Build/Products/Debug-iphonesimulator/Bookshelf.app
xcrun simctl install "$DEVICE_ID" "$APP"
xcrun simctl terminate "$DEVICE_ID" com.readingbook.bookshelf || true
xcrun simctl launch "$DEVICE_ID" com.readingbook.bookshelf --ui-testing --reset --screenshots
sleep 3
xcrun simctl io "$DEVICE_ID" screenshot dist/screenshots/01-bookshelf.png
# Named attachments from all UI screens are also retained in TestResults.xcresult.
xcrun xcresulttool export attachments --path build/TestResults.xcresult --output-path dist/screenshots/attachments || true
