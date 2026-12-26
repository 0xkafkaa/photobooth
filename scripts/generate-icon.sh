#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT
swift scripts/generate-icon.swift "$TEMP_DIR/AppIcon.iconset"
iconutil -c icns "$TEMP_DIR/AppIcon.iconset" -o Resources/AppIcon.icns
cp "$TEMP_DIR/AppIcon.iconset/icon_512x512@2x.png" Resources/AppIcon.png
