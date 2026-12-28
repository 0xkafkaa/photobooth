#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT
swiftc Sources/Mirror/CharacterStyle.swift Sources/Mirror/ASCIIColorScheme.swift Sources/Mirror/VideoRenderer.swift Sources/Mirror/VHSEffect.swift Sources/Mirror/CartoonEffect.swift Sources/Mirror/ASCIIEffect.swift Sources/Mirror/SubjectIsolation.swift Sources/Mirror/PortraitFraming.swift Tests/VHSSmoke/main.swift -o "$TEMP_DIR/test-vhs"
"$TEMP_DIR/test-vhs"
