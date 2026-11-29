import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

class DownloadJob {
  DownloadJob(this.id, this.request);
  final String id;
  final Map<String, dynamic> request;
  String state = 'queued';
  String message = 'En cola';
  String title = '';
  String speed = '';
  String eta = '';
  double? progress;
  int saved = 0;
  final List<String> logs = [];
  bool get active => ['queued', 'running', 'cancelling'].contains(state);
}

class Backend extends ChangeNotifier {
  Process? _process;
  bool ready = false;
  bool connected = false;
  bool _disposed = false;
  String message = 'Conectando con el motor Rust…';
  final List<DownloadJob> jobs = [];
  int _sequence = 0;

  Future<void> start() async {
    try {
      final executable =
          Platform.environment['MOONMUSIC_BACKEND'] ??
          '${File(Platform.resolvedExecutable).parent.path}/moonmusic-backend';
      final process = await Process.start(executable, []);
      _process = process;
      if (_disposed) {
        await close();
        return;
      }
      process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              try {
                _event(jsonDecode(line) as Map<String, dynamic>);
              } catch (error) {
                message = 'Respuesta inválida del motor: $error';
                _notify();
              }
            },
            onError: (Object error) {
              message = '$error';
              _notify();
            },
          );
      process.stderr.transform(utf8.decoder).listen((text) {
        message = text.trim();
        _notify();
      });
      unawaited(
        process.exitCode.then((code) {
          ready = false;
          connected = false;
          message = 'El motor se cerró ($code). Reinicia MoonMusic.';
          for (final job in jobs.where((job) => job.active)) {
            job.state = 'failed';
            job.message = message;
          }
          _notify();
        }),
      );
    } catch (error) {
      message = 'No se pudo iniciar el motor Rust: $error';
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _event(Map<String, dynamic> event) {
    if (event['event'] == 'ready') {
      connected = true;
      ready = event['available'] == true;
      final missing = (event['dependencies'] as List)
          .where((item) => item['available'] != true)
          .map((item) => item['name'])
          .join(', ');
      message = ready
          ? 'Motor listo · hasta 2 tareas simultáneas'
          : 'Falta instalar: $missing';
    } else {
      final matches = jobs.where((job) => job.id == event['id']);
      if (matches.isEmpty) {
        if (event['event'] == 'error') message = '${event['message']}';
        _notify();
        return;
      }
      final job = matches.first;
      switch (event['event']) {
        case 'status':
          job.state = event['state'] as String;
          job.message = event['message'] as String;
          if (job.state == 'completed') job.progress = 100;
        case 'progress':
          job.progress = (event['percent'] as num?)?.toDouble();
          job.speed = '${event['speed']}';
          job.eta = '${event['eta']}';
        case 'track':
          job.title = '${event['title']}';
          job.progress = null;
        case 'saved':
          job.saved++;
          job.logs.add('Guardado: ${event['path']}');
        case 'log':
          job.logs.add('${event['message']}');
        case 'error':
          job.state = 'failed';
          job.message = '${event['message']}';
      }
      if (job.logs.length > 200) job.logs.removeRange(0, job.logs.length - 200);
    }
    _notify();
  }

  void _send(Map<String, dynamic> command) {
    if (_process == null) throw StateError('Motor desconectado');
    _process!.stdin.writeln(jsonEncode(command));
  }

  void download(Map<String, dynamic> request) {
    if (!ready) return;
    final id = '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';
    final job = DownloadJob(id, Map.of(request));
    jobs.insert(0, job);
    try {
      _send({'command': 'download', 'id': id, ...request});
    } catch (error) {
      job.state = 'failed';
      job.message = '$error';
    }
    _notify();
  }

  void cancel(DownloadJob job) {
    try {
      _send({'command': 'cancel', 'id': job.id});
      job.state = 'cancelling';
      job.message = 'Cancelando…';
    } catch (error) {
      job.message = '$error';
    }
    _notify();
  }

  Future<void> close() async {
    final process = _process;
    if (process == null) return;
    try {
      _send({'command': 'shutdown'});
      await process.stdin.close();
      await process.exitCode;
    } catch (_) {
      /* EOF also tells Rust to cancel every child. */
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(close());
    super.dispose();
  }
}
