#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"
APP="$PWD/dist/Mirror.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# Never overwrite the inode of a running, signed executable: macOS can kill
# that process on a later code-page fault. Install a fresh inode by rename.
STAGING="$(mktemp -d "$PWD/dist/.mirror-build.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT
cp "$BIN_DIR/Mirror" "$STAGING/Mirror"
mv -f "$STAGING/Mirror" "$APP/Contents/MacOS/Mirror"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [[ ! -f Resources/AppIcon.icns ]]; then
    bash scripts/generate-icon.sh
fi
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"

if [[ "${1:-}" != "--build-only" ]]; then
    open "$APP"
fi
