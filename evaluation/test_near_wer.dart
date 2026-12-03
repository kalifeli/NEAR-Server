// Prove locali dello strumento, senza caricare Whisper né contattare uno smartphone.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import '../tool/near_wer.dart' as evaluation;

void check(bool condition, String name) {
  if (!condition) throw StateError('Test fallito: $name');
  stdout.writeln('OK: $name');
}

File wavFixture(Directory root) {
  const frames = 11520; // 240 ms, stereo, 48 kHz.
  final bytes = Uint8List(44 + frames * 4);
  final data = ByteData.sublistView(bytes);
  void ascii(int start, String text) => bytes.setRange(start, start + text.length, asciiEncode(text));
  ascii(0, 'RIFF'); data.setUint32(4, bytes.length - 8, Endian.little);
  ascii(8, 'WAVE'); ascii(12, 'fmt ');
  data.setUint32(16, 16, Endian.little); data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 2, Endian.little); data.setUint32(24, 48000, Endian.little);
  data.setUint32(28, 192000, Endian.little); data.setUint16(32, 4, Endian.little);
  data.setUint16(34, 16, Endian.little); ascii(36, 'data');
  data.setUint32(40, frames * 4, Endian.little);
  for (var frame = 0; frame < frames; frame++) {
    data.setInt16(44 + frame * 4, 13107, Endian.little); // sinistro ~0.4
    data.setInt16(46 + frame * 4, 6554, Endian.little); // destro ~0.2
  }
  return File('${root.path}/fixture.wav')..writeAsBytesSync(bytes);
}

List<int> asciiEncode(String value) => ascii.encode(value);

Future<void> withMock(String mode, evaluation.PreparedAudio audio, Future<void> Function(Uri, Map<String, dynamic>) action) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final state = <String, dynamic>{'bytes': 0, 'frames': 0, 'ack_sent': false};
  final sockets = <WebSocket>[];
  final pending = <Future<void>>[];
  Future<void> handle(HttpRequest request) async {
    WebSocket? socket;
    try {
      socket = await WebSocketTransformer.upgrade(request);
      sockets.add(socket);
      final elapsed = Stopwatch();
      await for (final message in socket) {
        if (message is String) {
          final decoded = jsonDecode(message) as Map;
          if (decoded['type'] == 'audio_start') {
            check(decoded['content'] == evaluation.audioFormat, '$mode: formato del protocollo');
            if (mode == 'server_error') {
              socket.add(jsonEncode({'type': 'error', 'content': 'errore simulato'}));
            } else if (mode == 'malformed') {
              socket.add('{');
            } else if (mode != 'no_ack') {
              await Future<void>.delayed(const Duration(milliseconds: 35));
              state['ack_sent'] = true;
              socket.add(jsonEncode({'type': 'ack', 'content': 'audio_start'}));
              elapsed.start();
            }
          } else if (decoded['type'] == 'audio_end') {
            state['end_ms'] = elapsed.elapsedMilliseconds;
            socket.add(jsonEncode({'type': 'ack', 'content': 'audio_end'}));
            if (mode == 'close') {
              await socket.close();
            } else if (mode != 'no_final') {
              await Future<void>.delayed(const Duration(milliseconds: 80));
              socket.add(jsonEncode({'type': 'transcription_final', 'content': 'ciao mondo'}));
            }
          }
        } else {
          check(state['ack_sent'] == true, '$mode: attesa ACK prima dei campioni');
          final frame = Uint8List.fromList(message as List<int>);
          state['bytes'] = (state['bytes'] as int) + frame.length;
          state['frames'] = (state['frames'] as int) + 1;
          if (!state.containsKey('first_sample')) {
            state['first_sample'] = ByteData.sublistView(frame).getFloat32(0, Endian.little);
            socket.add(jsonEncode({'type': 'transcription', 'content': 'testo provvisorio diverso'}));
          }
        }
      }
    } finally {
      await socket?.close();
    }
  }
  final listener = server.listen((request) {
    final work = handle(request);
    pending.add(work);
    unawaited(work.catchError((Object error) { state['mock_error'] = '$error'; }));
  });
  try {
    await action(Uri.parse('ws://127.0.0.1:${server.port}/ws'), state);
  } finally {
    for (final socket in sockets) {
      try { await socket.close().timeout(const Duration(seconds: 2)); } catch (_) {}
    }
    await listener.cancel();
    await server.close(force: true);
    await Future.wait(pending.map((p) => p.catchError((Object _) {})));
  }
  check(!state.containsKey('mock_error'), '$mode: nessun errore nel server di prova');
}

Future<void> main() async {
  var score = evaluation.wordErrorRate('Io vado al mare.', 'io vado nel mare oggi');
  check(score['substitutions'] == 1 && score['insertions'] == 1 && score['deletions'] == 0 && score['wer_percent'] == 50, 'sostituzione e inserimento');
  score = evaluation.wordErrorRate('uno due tre', 'uno tre');
  check(score['deletions'] == 1, 'omissione');
  check(evaluation.wordErrorRate('uno due tre', '')['wer_percent'] == 100, 'trascrizione finale vuota');
  check(evaluation.wordErrorRate('ciao', 'ciao uno due tre')['wer_percent'] == 300, 'WER superiore al 100%');
  check(evaluation.wordErrorRate('PERCHÉ, l’amico?', "perche\u0301 l'amico")['wer_percent'] == 0, 'accenti, maiuscole e apostrofi');
  check(evaluation.wordErrorRate('quindici', '15')['wer_percent'] == 100, 'nessuna conversione implicita dei numeri');
  var refused = false;
  try { evaluation.wordErrorRate('', 'ciao'); } on FormatException { refused = true; }
  check(refused, 'riferimento vuoto rifiutato');
  final weighted = evaluation.summarize([
    {'status': 'completed', 'score': evaluation.wordErrorRate(List.filled(100, 'ciao').join(' '), List.filled(100, 'ciao').join(' '))},
    {'status': 'completed', 'score': evaluation.wordErrorRate('uno', 'due')},
    {'status': 'final_timeout'},
  ]);
  check(((weighted['wer_percent'] as num) - 100 / 101).abs() < 1e-8 && weighted['failed_or_missing'] == 1, 'aggregazione per parole e separazione dei fallimenti');
  check(evaluation.summarize([{'status': 'server_error'}])['wer_percent'] == null, 'nessun WER inventato se tutte le prove falliscono');
  check(evaluation.readManifest(File('evaluation/manifest.json')).length == 15, 'quindici riferimenti caricati');

  final root = Directory.systemTemp.createTempSync('near-wer-test-');
  try {
    final source = wavFixture(root);
    final reference = File('${root.path}/reference.txt')..writeAsStringSync('ciao bel mondo');
    final trial = evaluation.Trial('R01', source, reference, 'ciao bel mondo', 'prova_locale', 'voce_simulata');
    final audio = await evaluation.prepareAudio(trial);
    check((audio.seconds - 0.24).abs() < 1e-8 && audio.bytes.length == 46080, 'conversione mono float32 a 48 kHz');
    check((ByteData.sublistView(audio.bytes).getFloat32(0, Endian.little) - 0.3).abs() < 0.0001, 'media stereo (L+R)/2 senza aumento di volume');
    await withMock('success', audio, (uri, state) async {
      final out = Directory('${root.path}/run');
      await evaluation.runEvaluation([trial], uri, out, device: 'SERVER SIMULATO — NON WHISPER');
      final summary = jsonDecode(File('${out.path}/summary.json').readAsStringSync());
      check(summary['completed'] == 1 && (summary['wer_percent'] - 100 / 3).abs() < 1e-8, 'salvataggio e conteggio automatico della trascrizione finale');
      check(File('${out.path}/transcripts/R01.txt').readAsStringSync() == 'ciao mondo', 'gli aggiornamenti intermedi non sono concatenati');
      check(state['bytes'] == audio.bytes.length && (state['end_ms'] as int) >= 210, 'invio completo e progressivo alla durata dell’audio');
      final record = jsonDecode(File('${out.path}/trials/R01.json').readAsStringSync());
      check(record['final_wait_seconds'] >= 0.05, 'attesa del finale anche dopo entrambi gli ACK');
      check(File('${out.path}/risultati.csv').readAsStringSync().contains('33,333'), 'CSV con decimali italiani');
      final corrected = evaluation.Trial('R01', source, reference, 'ciao mondo', 'prova_locale', 'voce_simulata');
      evaluation.rescore([corrected], out);
      final rescore = out.listSync().whereType<Directory>().singleWhere((d) => d.path.contains('ricalcolo_'));
      final rescored = jsonDecode(File('${rescore.path}/summary.json').readAsStringSync());
      check(rescored['wer_percent'] == 0 && jsonDecode(File('${out.path}/summary.json').readAsStringSync())['wer_percent'] != 0, 'ricalcolo senza sovrascrivere i risultati precedenti');
    });
    for (final test in {'server_error': 'server_error', 'malformed': 'protocol_error', 'no_ack': 'ack_timeout', 'no_final': 'final_timeout', 'close': 'connection_closed'}.entries) {
      await withMock(test.key, audio, (uri, state) async {
        String? kind;
        try {
          await evaluation.transcribeAudio(audio, uri, File('${root.path}/${test.key}.jsonl'),
              ackTimeout: const Duration(milliseconds: 180), finalTimeout: const Duration(milliseconds: 180));
        } on evaluation.TrialFailure catch (error) { kind = error.kind; }
        check(kind == test.value, 'errore distinto: ${test.value}');
      });
    }
    stdout.writeln('\nTutte le verifiche locali superate. Nessuna prova ASR sullo smartphone è stata eseguita.');
  } finally {
    root.deleteSync(recursive: true);
  }
}
