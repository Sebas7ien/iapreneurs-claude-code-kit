#!/bin/bash
# Builds dist/Jarvis-<version>.pkg installing Jarvis.app into /Applications (unsigned, not notarized).
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "build-pkg: $1" >&2; exit 1; }

scripts/build-app.sh || fail "build-app.sh failed (swift build or codesign)"

APP=dist/Jarvis.app
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")" \
    || fail "cannot read version from Info.plist"
COMPONENT=dist/Jarvis-component.pkg
PKG="dist/Jarvis-$VERSION.pkg"

rm -f "$COMPONENT" "$PKG"
pkgbuild --component "$APP" --install-location /Applications "$COMPONENT" || fail "pkgbuild failed"
productbuild --package "$COMPONENT" "$PKG" || fail "productbuild failed"
rm -f "$COMPONENT"
echo "Built $PKG"
