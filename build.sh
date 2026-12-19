#!/bin/bash
# Builds Perch and wraps it in an ad-hoc signed .app bundle.
#   ./build.sh        build build/Perch.app
#   ./build.sh run    build, then (re)launch it
set -euo pipefail
cd "$(dirname "$0")"

APP="build/Perch.app"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/Perch"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Perch"
cp Resources/Info.plist "$APP/Contents/Info.plist"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"

codesign --force --sign - "$APP"
echo "Built $APP"

if [ "${1:-}" = "run" ]; then
    pkill -x Perch 2>/dev/null || true
    open "$APP"
fi
