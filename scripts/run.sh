#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"
APP="$PWD/dist/Mirror.app"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN_DIR/Mirror" "$APP/Contents/MacOS/Mirror"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"

if [[ "${1:-}" != "--build-only" ]]; then
    open "$APP"
fi
