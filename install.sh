#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
for dependency in cargo yt-dlp ffmpeg ffprobe; do
  if ! command -v "$dependency" >/dev/null; then
    echo "Falta $dependency. Consulta README.md." >&2
    exit 1
  fi
done
bash scripts/build.sh
bundle="frontend/build/linux/x64/release/bundle"
if [[ ! -d "$bundle" ]]; then bundle="frontend/build/linux/arm64/release/bundle"; fi
base="$HOME/.local/share/moonmusic"
mkdir -p "$base/native" "$HOME/.local/bin" "$HOME/.local/share/applications"
cp -a "$bundle/." "$base/native/"
cat > "$HOME/.local/bin/moonmusic" <<'LAUNCHER'
#!/usr/bin/env bash
export PATH="$HOME/.local/bin:$PATH"
exec "$HOME/.local/share/moonmusic/native/moonmusic" "$@"
LAUNCHER
chmod +x "$HOME/.local/bin/moonmusic"
cat > "$HOME/.local/share/applications/moonmusic.desktop" <<DESKTOP
[Desktop Entry]
Name=MoonMusic
Comment=Descarga audio, videos y playlists de YouTube
Exec="$HOME/.local/bin/moonmusic"
Icon=audio-x-generic
Terminal=false
Type=Application
Categories=AudioVideo;Audio;Video;
DESKTOP
echo 'MoonMusic Rust + Flutter instalado. La instalación anterior y las canciones se conservan.'
