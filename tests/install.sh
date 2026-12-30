#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
for project in . legacy patched; do
  npm ci --prefix "$project" --no-fund --no-audit --ignore-scripts
done
patch_file=$(mktemp)
trap 'rm -f "$patch_file"' EXIT
url=https://raw.githubusercontent.com/evmts/tevm-test/bf2f937afbaf96ce761624ae400dd346ca9e272c
curl --fail --silent --show-error --retry 2 --max-time 60 \
  "$url/patches/@tevm__common@1.0.0-rc.151.patch" -o "$patch_file"
echo "105ad781c803a7965a5b3196f745649e60285a05ee1fdacd3ce55ec5c1ba5bd3  $patch_file" | sha256sum -c -
(cd patched/node_modules/@tevm/common && patch -p1 --batch < "$patch_file")
