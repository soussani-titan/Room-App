#!/bin/bash
# Builds an unsigned IPA into build/. Needs BUILD_NUMBER and COMMIT_SHA.
set -euo pipefail
version=$(tr -d '[:space:]' < VERSION)
xcodebuild archive \
  -project SpaceDraft.xcodeproj -scheme SpaceDraft -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/SpaceDraft.xcarchive \
  MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" SD_COMMIT_SHA="$COMMIT_SHA" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""
app=build/SpaceDraft.xcarchive/Products/Applications/SpaceDraft.app
test -x "$app/SpaceDraft"
built=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Info.plist")
test "$built" = "$version"
families=$(plutil -extract UIDeviceFamily json -o - "$app/Info.plist")
test "$families" = "[1]" || { echo "error: expected iPhone only, got UIDeviceFamily $families"; exit 1; }
mkdir -p build/Payload
cp -R "$app" build/Payload/
ipa="SpaceDraft-$version-${COMMIT_SHA:0:7}.ipa"
(cd build && zip -qry "$ipa" Payload && rm -rf Payload)
ls -lh "build/$ipa"
