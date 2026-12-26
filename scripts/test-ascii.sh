#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT
swiftc Sources/Mirror/CharacterStyle.swift Sources/Mirror/ASCIIColorScheme.swift Sources/Mirror/ASCIIEffect.swift Tests/ASCIISmoke/main.swift -o "$TEMP_DIR/test-ascii"
"$TEMP_DIR/test-ascii"
