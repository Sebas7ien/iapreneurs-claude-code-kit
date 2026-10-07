#!/bin/bash
# Builds dist/Jarvis.app (release binary + Info.plist + icon), ad-hoc signed.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "build-app: $1" >&2; exit 1; }

APP=dist/Jarvis.app
swift build -c release || fail "swift build failed"
BIN="$(swift build -c release --show-bin-path)/Jarvis"
[ -x "$BIN" ] || fail "release binary not found at $BIN"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Jarvis"
cp Sources/Jarvis/Info.plist "$APP/Contents/Info.plist"
swift scripts/make-icon.swift "$APP/Contents/Resources/AppIcon.icns" || fail "icon generation failed"

codesign --force --deep --sign - "$APP" || fail "codesign failed"
codesign --verify --deep --strict "$APP" || fail "codesign verification failed"
echo "Built $APP"
