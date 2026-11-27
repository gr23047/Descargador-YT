# MoonMusic
Aplicación gráfica Python/Tk para descargar audio autorizado de playlists compatibles con yt-dlp. Debian 13, Mint y CachyOS/Arch.

## Instalación
Descomprime el ZIP, abre una terminal en la carpeta playlist-music y ejecuta `bash install.sh`. Busca MoonMusic en el menú o ejecuta `~/.local/bin/moonmusic`.

Pega un enlace, elige destino, formato y calidad y pulsa Descargar playlist. La barra indica progreso por canción; el texto muestra el índice cuando la fuente lo proporciona. Los archivos se organizan por playlist. El historial evita repetir descargas en la misma carpeta (desactívalo si cambias de formato). La calidad elegida no mejora la calidad original; FLAC tampoco recupera información perdida. 0 significa mejor calidad variable cuando el códec lo admite.

Actualización: `~/.local/share/moonmusic/venv/bin/python -m pip install -U 'yt-dlp[default]'`.
Algunas fuentes pueden exigir un runtime JavaScript compatible (consulta https://github.com/yt-dlp/yt-dlp/wiki/EJS), o no permitir descargas. No se eluden DRM ni restricciones de acceso. Spotify no está soportado como fuente de audio. Usa solo material autorizado.

Desinstalación: elimina ~/.local/share/moonmusic, ~/.local/bin/moonmusic y ~/.local/share/applications/moonmusic.desktop. Las canciones se conservan.
