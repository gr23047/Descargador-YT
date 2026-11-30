# MoonMusic · Rust + Flutter

Aplicación de escritorio para Linux que descarga audio, videos individuales y playlists de YouTube. Interfaz Flutter/Dart, coordinador nativo Rust y extracción mediante yt-dlp + FFmpeg. `app.py` conserva la implementación anterior de Python/Tk como referencia.

## Funciones

- Audio MP3, M4A, Opus y FLAC; video MP4 y MKV.
- Video hasta 480p, 720p, 1080p, 1440p, 2160p o mejor disponible. Las resoluciones son límites máximos, sujetos a la fuente.
- Interruptor explícito de playlist completa/video individual, incluso en enlaces con `list=`.
- Cola de hasta 100 trabajos pendientes, dos trabajos simultáneos en destinos diferentes y entre 1 y 8 fragmentos paralelos por descarga (4 por defecto).
- Progreso del archivo actual, velocidad, tiempo estimado, archivos guardados y registro limitado a las últimas 200 líneas por trabajo.
- Cancelación de yt-dlp y sus procesos FFmpeg, reintento y reanudación de fragmentos disponibles.
- Historial independiente por formato/calidad y archivos guardados directamente en la carpeta elegida, sin subcarpetas por calidad o playlist. Los trabajos con el mismo destino se serializan para evitar escrituras simultáneas en archivos e historial.

Rust mantiene la interfaz libre de tareas bloqueantes; no elimina los límites de red, de YouTube ni el coste de convertir audio. MP4 intenta seleccionar pistas MP4/M4A y remultiplexar sin recodificar; si los códecs originales no caben en MP4, prueba MKV. FLAC no recupera calidad perdida. La tasa de audio no se aplica de igual manera a todos los códecs.

## Requisitos

Linux, Rust/Cargo (edition 2024), Flutter con Dart 3.13.5 o posterior compatible, yt-dlp actualizado, FFmpeg/ffprobe y xdg-utils. Para compilar Flutter: Clang, CMake, Ninja, pkg-config y desarrollo de GTK 3.

Debian/Mint:

```bash
sudo apt-get install clang cmake ninja-build pkg-config libgtk-3-dev libstdc++-12-dev ffmpeg xdg-utils python3-venv
```

Arch/CachyOS:

```bash
sudo pacman -S --needed clang cmake ninja pkgconf gtk3 ffmpeg xdg-utils python
```

Instala Rust y Flutter según sus instrucciones oficiales. Instala yt-dlp con su distribución oficial o en un entorno aislado y expón el ejecutable en PATH. Algunas descargas de YouTube necesitan un runtime JavaScript compatible y los componentes EJS; consulta [yt-dlp](https://github.com/yt-dlp/yt-dlp) y [EJS](https://github.com/yt-dlp/yt-dlp/wiki/EJS).

## Compilar y ejecutar

Desde la raíz del repositorio:

```bash
bash scripts/build.sh
bash scripts/run.sh
```

El script busca Flutter en PATH o en `~/development/flutter/bin/flutter`. También acepta `FLUTTER_BIN=/ruta/flutter/bin/flutter`. El bundle completo queda en `frontend/build/linux/x64/release/bundle` (o `arm64`), con el backend Rust al lado del ejecutable. Conserva también `lib/` y `data/` al moverlo.

Para instalar en el menú de aplicaciones:

```bash
bash install.sh
```

El instalador compila y copia el bundle a `~/.local/share/moonmusic/native`, crea `~/.local/bin/moonmusic` y la entrada del menú. Conserva la instalación Python antigua y los archivos descargados; el lanzador pasa a usar la versión nativa. No instala paquetes del sistema automáticamente.

## Uso

1. Pega el enlace de YouTube.
2. Elige **Solo audio** o **Video**, formato y calidad.
3. Activa **Descargar playlist completa**, o desactívalo para descargar solo el video del enlace.
4. Pulsa **Elegir carpeta…** para seleccionar el destino con el diálogo del sistema. También puedes escribir una ruta absoluta o `~/Music/MoonMusic`. Cancelar el diálogo conserva el destino anterior.
5. Pulsa **Descargar**. Las canciones y los videos se guardan directamente en el destino elegido, también al descargar playlists completas. Puedes agregar más trabajos, cancelarlos o reintentarlos desde la cola.

El progreso es por archivo/pista, no un porcentaje de toda la playlist. La cola y los registros son de la sesión; el historial de descargas y los fragmentos permanecen en disco. Al cerrar la ventana, Rust recibe EOF y cancela los procesos activos. El historial nuevo está separado del `.moonmusic-archive.txt` antiguo porque ahora distingue audio/video, formato y calidad. Desactivar el historial no sobrescribe archivos existentes: se mantiene la protección contra sobrescritura.

## Desarrollo y verificación

```bash
cargo test --manifest-path backend/Cargo.toml
cargo clippy --manifest-path backend/Cargo.toml --all-targets -- -D warnings
cargo build --manifest-path backend/Cargo.toml
python3 backend/tests/protocol.py
cd frontend
flutter analyze
flutter test
MOONMUSIC_BACKEND="$(realpath ../backend/target/debug/moonmusic-backend)" flutter run -d linux
```

`protocol.py` usa un extractor simulado y prueba el protocolo real, progreso, éxito/error, validación de URL, cancelación en cola, cancelación del grupo de procesos y cierre por EOF. No descarga material externo. Las pruebas de interfaz comprueban el cambio audio/video y ventanas compactas.

## Arquitectura

- `frontend/lib/main.dart`: interfaz Material 3 en español.
- `frontend/lib/backend.dart`: proceso Rust, protocolo JSON Lines y estado de trabajos.
- `backend/src/main.rs`: validación, cola, construcción de argumentos y supervisión de procesos.
- `scripts/build.sh`, `scripts/run.sh`, `install.sh`: compilación, ejecución e instalación.

La comunicación usa stdin/stdout, sin servidor HTTP ni puertos abiertos. Cada línea contiene un objeto JSON. Comandos: `download`, `cancel`, `shutdown`; eventos: `ready`, `status`, `progress`, `track`, `saved`, `log`, `error`. El backend acepta únicamente enlaces HTTP(S) de YouTube/youtu.be y opciones enumeradas, y lanza yt-dlp sin shell ni configuración externa. `MOONMUSIC_BACKEND` permite elegir el binario durante desarrollo.

Esta entrega incluye Linux; no incluye runners Android, iOS, macOS o Windows. La gestión de grupos de procesos del backend usa APIs Unix.

Usa únicamente contenido autorizado. No se eluden DRM ni restricciones de acceso.
