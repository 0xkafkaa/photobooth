#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT
swiftc Sources/Mirror/CartoonEffect.swift Tests/CartoonSmoke/main.swift -o "$TEMP_DIR/test-cartoon"
"$TEMP_DIR/test-cartoon"
