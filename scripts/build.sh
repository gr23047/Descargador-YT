#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
flutter_bin="${FLUTTER_BIN:-flutter}"
if ! command -v "$flutter_bin" >/dev/null; then
  if [[ -x "$HOME/development/flutter/bin/flutter" ]]; then
    flutter_bin="$HOME/development/flutter/bin/flutter"
  else
    echo 'Flutter no está en PATH. Define FLUTTER_BIN=/ruta/flutter/bin/flutter.' >&2
    exit 1
  fi
fi
cargo build --release --locked --manifest-path backend/Cargo.toml
(cd frontend && "$flutter_bin" build linux --release)
bundle="frontend/build/linux/x64/release/bundle"
if [[ ! -d "$bundle" ]]; then bundle="frontend/build/linux/arm64/release/bundle"; fi
cp backend/target/release/moonmusic-backend "$bundle/moonmusic-backend"
printf 'Aplicación lista: %s/%s/moonmusic\n' "$PWD" "$bundle"
