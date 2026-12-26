#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT
swiftc Sources/Mirror/PortraitFraming.swift Tests/PortraitSmoke/main.swift -o "$TEMP_DIR/test-portrait"
"$TEMP_DIR/test-portrait"
