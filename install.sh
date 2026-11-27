#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
if command -v apt-get >/dev/null; then
  sudo apt-get update
  sudo apt-get install -y python3 python3-tk python3-venv ffmpeg xdg-utils
elif command -v pacman >/dev/null; then
  sudo pacman -S --needed python tk ffmpeg xdg-utils
else
  echo 'Instala Python 3, Tk, venv, ffmpeg y xdg-utils antes de continuar.'
fi
base="$HOME/.local/share/moonmusic"
mkdir -p "$base" "$HOME/.local/bin" "$HOME/.local/share/applications"
cp app.py "$base/app.py"
python3 -m venv "$base/venv"
"$base/venv/bin/python" -m pip install -U 'yt-dlp[default]'
cat > "$HOME/.local/bin/moonmusic" <<'EOF'
#!/usr/bin/env bash
exec "$HOME/.local/share/moonmusic/venv/bin/python" "$HOME/.local/share/moonmusic/app.py" "$@"
EOF
chmod +x "$HOME/.local/bin/moonmusic"
cat > "$HOME/.local/share/applications/moonmusic.desktop" <<EOF
[Desktop Entry]
Name=MoonMusic
Comment=Descarga de audio por playlists
Exec="$HOME/.local/bin/moonmusic"
Icon=audio-x-generic
Terminal=false
Type=Application
Categories=AudioVideo;Audio;
EOF
echo 'MoonMusic instalado. Búscalo en el menú de aplicaciones.'
