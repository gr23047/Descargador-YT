#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
for arch in x64 arm64; do
  bundle="frontend/build/linux/$arch/release/bundle"
  if [[ -x "$bundle/moonmusic" && -x "$bundle/moonmusic-backend" ]]; then
    exec "$bundle/moonmusic" "$@"
  fi
done
echo 'Primero compila con bash scripts/build.sh.' >&2
exit 1
