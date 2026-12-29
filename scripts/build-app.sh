#!/bin/bash
# Builds DisplayBar.app and a zip of it in dist/, signed ad hoc.
#
#   scripts/build-app.sh [version]
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:-0.1.0}"
APP="dist/DisplayBar.app"
ID="io.github.displaybar.DisplayBar"

swift build -c release
BIN="$(swift build -c release --show-bin-path)"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/DisplayBar" "$BIN/displayctl" "$APP/Contents/MacOS/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
sed -e "s/\$(BUNDLE_IDENTIFIER)/$ID/" \
    -e "s/\$(VERSION)/$VERSION/" -e "s/\$(BUILD_NUMBER)/1/" \
    Resources/Info.plist > "$APP/Contents/Info.plist"
codesign --force --sign - "$APP/Contents/MacOS/displayctl"
# An ad hoc signature normally identifies one exact build, so macOS would forget
# the Accessibility permission after each. This identifies the app by its name
# instead. Any app using the same identifier would pass as this one: sign with a
# certificate before giving the app to others.
codesign --force --sign - --requirements "=designated => identifier \"$ID\"" "$APP"
codesign --verify --strict "$APP"
ZIP="dist/DisplayBar-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
echo "Built $APP and $ZIP"
