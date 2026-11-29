import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'backend.dart';

void main() => runApp(const MoonMusicApp());

class MoonMusicApp extends StatelessWidget {
  const MoonMusicApp({super.key, this.backend});
  final Backend? backend;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'MoonMusic',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff5b9bd5),
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: const Color(0xff0a0a0a),
      useMaterial3: true,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xff1a1d24),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
      cardTheme: const CardThemeData(color: Color(0xff111318), elevation: 0),
    ),
    home: DownloadPage(backend: backend),
  );
}

class DownloadPage extends StatefulWidget {
  const DownloadPage({super.key, this.backend});
  final Backend? backend;
  @override
  State<DownloadPage> createState() => _DownloadPageState();
}

class _DownloadPageState extends State<DownloadPage> {
  late final Backend backend;
  final url = TextEditingController();
  final folder = TextEditingController(
    text: '${Platform.environment['HOME'] ?? '/tmp'}/Music/MoonMusic',
  );
  final form = GlobalKey<FormState>();
  String mode = 'audio';
  String format = 'mp3';
  String quality = '192K';
  bool playlist = true;
  bool skip = true;
  bool choosingFolder = false;
  double fragments = 4;

  @override
  void initState() {
    super.initState();
    backend = widget.backend ?? Backend();
    unawaited(backend.start());
  }

  @override
  void dispose() {
    backend.dispose();
    url.dispose();
    folder.dispose();
    super.dispose();
  }

  Future<void> openFolder(String path) async {
    try {
      final expanded = path.startsWith('~/')
          ? '${Platform.environment['HOME']}/${path.substring(2)}'
          : path;
      await Directory(expanded).create(recursive: true);
      final result = await Process.run('xdg-open', [expanded]);
      if (result.exitCode != 0) throw Exception(result.stderr);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo abrir la carpeta: $error')),
        );
      }
    }
  }

  Future<void> chooseFolder() async {
    if (choosingFolder) return;
    setState(() => choosingFolder = true);
    try {
      final current = folder.text.trim();
      final home = Platform.environment['HOME'];
      final expanded = current.startsWith('~/') && home != null
          ? '$home/${current.substring(2)}'
          : current;
      final initial =
          expanded.startsWith('/') && await Directory(expanded).exists()
          ? expanded
          : home;
      final selected = await getDirectoryPath(
        initialDirectory: initial,
        confirmButtonText: 'Elegir carpeta',
      );
      if (mounted && selected != null) {
        folder.text = selected;
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo elegir la carpeta: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => choosingFolder = false);
    }
  }

  void submit() {
    if (!form.currentState!.validate()) return;
    backend.download({
      'url': url.text.trim(),
      'folder': folder.text.trim(),
      'mode': mode,
      'format': format,
      'quality': quality,
      'playlist': playlist,
      'skip_existing': skip,
      'fragments': fragments.round(),
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: backend,
    builder: (context, _) => Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1160),
            child: ListView(
              padding: const EdgeInsets.all(28),
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xff5b9bd5),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(
                        Icons.graphic_eq,
                        color: Colors.black,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'MoonMusic',
                            style: TextStyle(
                              fontSize: 27,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Tu colección, a tu ritmo.',
                            style: TextStyle(color: Colors.white54),
                          ),
                        ],
                      ),
                    ),
                    const Chip(
                      label: Text('DESKTOP'),
                      avatar: Icon(Icons.desktop_windows, size: 16),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                const Text(
                  'Dale play. Incluso sin conexión.',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -1,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Audio, videos y playlists de YouTube en un solo lugar.',
                  style: TextStyle(color: Colors.white60, fontSize: 16),
                ),
                const SizedBox(height: 24),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final editor = _editor();
                    final queue = _queue();
                    if (constraints.maxWidth < 850) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [editor, const SizedBox(height: 20), queue],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 6, child: editor),
                        const SizedBox(width: 22),
                        Expanded(flex: 5, child: queue),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Icon(
                      backend.ready ? Icons.check_circle : Icons.info_outline,
                      size: 16,
                      color: backend.ready
                          ? const Color(0xff5b9bd5)
                          : Colors.orangeAccent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        backend.message,
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Descarga únicamente contenido que tengas autorización para guardar.',
                  style: TextStyle(color: Colors.white38, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _editor() => Card(
    child: Padding(
      padding: const EdgeInsets.all(22),
      child: Form(
        key: form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'NUEVA DESCARGA',
              style: TextStyle(
                letterSpacing: 2,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Colors.white54,
              ),
            ),
            const SizedBox(height: 20),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'audio',
                  label: Text('Solo audio'),
                  icon: Icon(Icons.music_note),
                ),
                ButtonSegment(
                  value: 'video',
                  label: Text('Video'),
                  icon: Icon(Icons.movie_outlined),
                ),
              ],
              selected: {mode},
              onSelectionChanged: (selection) => setState(() {
                mode = selection.first;
                format = mode == 'audio' ? 'mp3' : 'mp4';
                quality = mode == 'audio' ? '192K' : '1080';
              }),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: url,
              decoration: InputDecoration(
                labelText: 'Enlace de YouTube',
                hintText: 'https://www.youtube.com/…',
                prefixIcon: const Icon(Icons.link),
                suffixIcon: IconButton(
                  tooltip: 'Pegar enlace',
                  icon: const Icon(Icons.content_paste),
                  onPressed: () async {
                    final data = await Clipboard.getData(Clipboard.kTextPlain);
                    if (mounted && data != null) url.text = data.text ?? '';
                  },
                ),
              ),
              validator: (value) {
                final parsed = Uri.tryParse(value?.trim() ?? '');
                if (parsed == null ||
                    !['http', 'https'].contains(parsed.scheme) ||
                    !(parsed.host == 'youtube.com' ||
                        parsed.host.endsWith('.youtube.com') ||
                        parsed.host == 'youtu.be')) {
                  return 'Introduce un enlace válido de YouTube';
                }
                return null;
              },
            ),
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Descargar playlist completa'),
              subtitle: const Text(
                'Desactívalo para guardar solo el video del enlace.',
              ),
              value: playlist,
              onChanged: (value) => setState(() => playlist = value),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    key: ValueKey('format-$mode'),
                    initialValue: format,
                    decoration: const InputDecoration(labelText: 'Formato'),
                    items:
                        (mode == 'audio'
                                ? ['mp3', 'm4a', 'opus', 'flac']
                                : ['mp4', 'mkv'])
                            .map(
                              (value) => DropdownMenuItem(
                                value: value,
                                child: Text(value.toUpperCase()),
                              ),
                            )
                            .toList(),
                    onChanged: (value) => setState(() => format = value!),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    key: ValueKey('quality-$mode'),
                    initialValue: quality,
                    decoration: const InputDecoration(labelText: 'Calidad'),
                    items:
                        (mode == 'audio'
                                ? ['128K', '192K', '256K', '320K', '0']
                                : [
                                    '480',
                                    '720',
                                    '1080',
                                    '1440',
                                    '2160',
                                    'best',
                                  ])
                            .map(
                              (value) => DropdownMenuItem(
                                value: value,
                                child: Text(
                                  ['0', 'best'].contains(value)
                                      ? 'Mejor disponible'
                                      : mode == 'audio'
                                      ? '$value bps'
                                      : '${value}p',
                                ),
                              ),
                            )
                            .toList(),
                    onChanged: (value) => setState(() => quality = value!),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: folder,
              decoration: InputDecoration(
                labelText: 'Carpeta de destino',
                prefixIcon: const Icon(Icons.folder_outlined),
                suffixIcon: IconButton(
                  tooltip: 'Abrir carpeta',
                  icon: const Icon(Icons.open_in_new),
                  onPressed: () => openFolder(folder.text.trim()),
                ),
              ),
              validator: (value) =>
                  value == null ||
                      !(value.startsWith('/') || value.startsWith('~/'))
                  ? 'Usa una ruta absoluta o ~/carpeta'
                  : null,
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: choosingFolder ? null : chooseFolder,
                icon: const Icon(Icons.create_new_folder_outlined),
                label: Text(
                  choosingFolder ? 'Seleccionando…' : 'Elegir carpeta…',
                ),
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Evitar descargas repetidas'),
              value: skip,
              onChanged: (value) => setState(() => skip = value!),
            ),
            Row(
              children: [
                const Icon(Icons.bolt, size: 18, color: Color(0xff5b9bd5)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('Fragmentos en paralelo: ${fragments.round()}'),
                ),
              ],
            ),
            Slider(
              value: fragments,
              min: 1,
              max: 8,
              divisions: 7,
              label: '${fragments.round()}',
              onChanged: (value) => setState(() => fragments = value),
            ),
            const Text(
              'La calidad depende del original. Las tareas en la misma carpeta se descargan por turnos.',
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: backend.ready ? submit : null,
              icon: const Icon(Icons.download_rounded),
              label: Text(
                playlist
                    ? 'Descargar playlist'
                    : 'Descargar ${mode == 'audio' ? 'audio' : 'video'}',
              ),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 20),
                backgroundColor: const Color(0xff5b9bd5),
                foregroundColor: Colors.black,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _queue() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          const Expanded(
            child: Text(
              'Tus descargas',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
            ),
          ),
          Chip(
            label: Text(
              '${backend.jobs.where((job) => job.active).length} activas',
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (backend.jobs.isEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 60, horizontal: 28),
            child: Column(
              children: [
                Icon(
                  Icons.library_music_outlined,
                  size: 56,
                  color: Colors.white.withValues(alpha: 0.25),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Tu próxima colección empieza aquí',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 17),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Pega un enlace y elige cómo guardarlo. Aquí verás el progreso de cada descarga.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54),
                ),
              ],
            ),
          ),
        ),
      ...backend.jobs.map(_job),
    ],
  );

  Widget _job(DownloadJob job) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                job.request['mode'] == 'audio'
                    ? Icons.music_note
                    : Icons.movie_outlined,
                color: const Color(0xff5b9bd5),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  job.title.isEmpty
                      ? (job.request['playlist'] == true
                            ? 'Playlist de YouTube'
                            : 'Video de YouTube')
                      : job.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              Text(
                '${job.request['format']}'.toUpperCase(),
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${job.request['url']}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white38, fontSize: 11),
          ),
          const SizedBox(height: 14),
          LinearProgressIndicator(
            value: job.state == 'running'
                ? (job.progress == null ? null : job.progress! / 100)
                : (job.progress ?? 0) / 100,
            minHeight: 5,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 10),
          Text(
            job.message,
            style: TextStyle(
              color: job.state == 'failed' ? Colors.redAccent : Colors.white70,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${job.saved} archivos guardados${job.state == 'running' ? ' · ${job.progress?.toStringAsFixed(0) ?? '…'}% · ${job.speed} · ${job.eta}' : ''}',
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
          Wrap(
            spacing: 8,
            children: [
              if (job.active)
                TextButton.icon(
                  onPressed: job.state == 'cancelling'
                      ? null
                      : () => backend.cancel(job),
                  icon: const Icon(Icons.close, size: 16),
                  label: const Text('Cancelar'),
                ),
              if (!job.active && job.state != 'completed')
                TextButton.icon(
                  onPressed: backend.ready
                      ? () => backend.download(job.request)
                      : null,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Reintentar'),
                ),
              TextButton.icon(
                onPressed: () => openFolder(job.request['folder'] as String),
                icon: const Icon(Icons.folder_open, size: 16),
                label: const Text('Carpeta'),
              ),
              TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Registro de descarga'),
                    content: SizedBox(
                      width: 650,
                      child: SingleChildScrollView(
                        child: SelectableText(
                          job.logs.isEmpty ? job.message : job.logs.join('\n'),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cerrar'),
                      ),
                    ],
                  ),
                ),
                child: const Text('Registro'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
