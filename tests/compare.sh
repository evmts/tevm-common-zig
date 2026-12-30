#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source tests/source.sh
zig build registry
node tests/generate.mjs "$reference/index.ts" "$reference/catalog.zon"
cmp src/catalog.zon "$reference/catalog.zon"
zig build fixture
node tests/compare.mjs "$reference/index.ts" "$reference/server.ts"
