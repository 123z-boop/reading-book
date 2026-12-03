#!/bin/bash
set -euo pipefail
mkdir -p build dist
xcodebuild -project Bookshelf.xcodeproj -scheme Bookshelf -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath build/device \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build > build/device-build.log 2>&1 || {
    tail -100 build/device-build.log; exit 1;
  }
APP=build/device/Build/Products/Release-iphoneos/Bookshelf.app
test -d "$APP"
/usr/libexec/PlistBuddy -c 'Print :MinimumOSVersion' "$APP/Info.plist"
lipo -verify_arch arm64 "$APP/Bookshelf"
# Only this task-owned staging directory is recreated.
rm -rf build/ipa-stage
mkdir -p build/ipa-stage/Payload
ditto "$APP" build/ipa-stage/Payload/Bookshelf.app
(cd build/ipa-stage && /usr/bin/zip -qry -y ../../dist/Bookshelf-unsigned.ipa Payload)
python3 scripts/verify-ipa.py dist/Bookshelf-unsigned.ipa | tee dist/ipa-verification.txt
shasum -a 256 dist/Bookshelf-unsigned.ipa > dist/SHA256SUMS.txt
