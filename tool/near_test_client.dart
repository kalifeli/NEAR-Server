// Test client for the NEAR server.
//
// Sends a WAV file to the server with the same protocol used by the headset
// (see PROTOCOL_EN.md / PROTOCOL_IT.md) and prints the transcription
// updates and the final result. It is used to test the server without
// Magic Leap 2.
//
// Usage:
//   dart run tool/near_test_client.dart <phone-IP> <file.wav> [--fast]
//
// The file must be a 48 kHz WAV, mono or stereo, 16-bit PCM or
// 32-bit float. To convert a recording:
//   ffmpeg -i recording.m4a -ac 1 -ar 48000 recording.wav
//
// By default the audio is sent in real time (one 100 ms block every
// 100 ms), as the headset does.
// With --fast the audio is sent all at once.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// Format declared in `audio_start`, identical to the headset's.
const String audioFormat = 'pcm_f32le;sample_rate=48000;channels=1';

/// Sample rate required by the protocol.
const int sampleRate = 48000;

/// Samples per binary message: 4800 samples = 100 ms of audio.
const int chunkSamples = 4800;

const String usage =
    'Uso: dart run tool/near_test_client.dart <IP-telefono> <file.wav> [--fast]';

Future<void> main(List<String> args) async {
  final fast = args.contains('--fast');
  final positional = args.where((a) => !a.startsWith('--')).toList();

  if (positional.length != 2) {
    stderr.writeln(usage);
    exitCode = 64;
    return;
  }

  final ipAddress = positional[0];
  final audioPath = positional[1];

  // 1. Read the audio file and convert it to mono float32 PCM.
  final Uint8List pcm;
  try {
    pcm = readWavAsMonoFloat32(await File(audioPath).readAsBytes());
  } on FileSystemException catch (e) {
    stderr.writeln('Impossibile leggere $audioPath: ${e.message}');
    exitCode = 66;
    return;
  } on FormatException catch (e) {
    stderr.writeln('File audio non valido: ${e.message}');
    exitCode = 65;
    return;
  }

  final seconds = pcm.length / 4 / sampleRate;
  print('File: $audioPath (${seconds.toStringAsFixed(1)} s di audio)');

  // 2. Connect to the server.
  final url = 'ws://$ipAddress:8080/ws';
  print('Connessione a $url');

  final WebSocket socket;
  try {
    socket = await WebSocket.connect(url).timeout(const Duration(seconds: 5));
  } catch (e) {
    stderr.writeln('Connessione non riuscita: $e');
    exitCode = 1;
    return;
  }

  final clock = Stopwatch()..start();
  final ackStart = Completer<void>();
  final finalText = Completer<String>();

  // Avoid "unhandled" errors if one of the two completers fails
  // before it is awaited.
  ackStart.future.ignore();
  finalText.future.ignore();

  void fail(String reason) {
    final error = StateError(reason);
    if (!ackStart.isCompleted) ackStart.completeError(error);
    if (!finalText.isCompleted) finalText.completeError(error);
  }

  // 3. Receive the server messages.
  final subscription = socket.listen(
    (data) {
      if (data is! String) return;

      final time = (clock.elapsedMilliseconds / 1000).toStringAsFixed(1);
      final Object? message;
      try {
        message = jsonDecode(data);
      } on FormatException {
        stderr.writeln('[$time s] messaggio non valido: $data');
        return;
      }
      if (message is! Map) return;

      final type = message['type'];
      final content = message['content'] is String ? message['content'] as String : '';

      switch (type) {
        case 'ack':
          print('[$time s] ack: $content');
          if (content == 'audio_start' && !ackStart.isCompleted) {
            ackStart.complete();
          }
        case 'transcription':
          print('[$time s] transcription: $content');
        case 'transcription_final':
          print('[$time s] transcription_final: $content');
          if (!finalText.isCompleted) finalText.complete(content);
        case 'error':
          stderr.writeln('[$time s] error: $content');
          fail('Errore dal server: $content');
        default:
          print('[$time s] $type: $content');
      }
    },
    onError: (Object error) => fail('Errore di connessione: $error'),
    onDone: () => fail('Connessione chiusa dal server'),
  );

  try {
    // 4. Open the session: audio is sent only after the ack.
    socket.add(jsonEncode({'type': 'audio_start', 'content': audioFormat}));
    await ackStart.future.timeout(const Duration(seconds: 10));

    // 5. Send the audio in 100 ms blocks, in sample order.
    const chunkBytes = chunkSamples * 4;
    for (var start = 0; start < pcm.length; start += chunkBytes) {
      final end = math.min(start + chunkBytes, pcm.length);
      socket.add(Uint8List.sublistView(pcm, start, end));
      if (!fast) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }

    // 6. Close the session and wait for the final result.
    socket.add(jsonEncode({'type': 'audio_end', 'content': ''}));
    final text = await finalText.future.timeout(const Duration(minutes: 2));

    print('');
    print('Trascrizione finale:');
    print(text.trim());
  } on TimeoutException {
    stderr.writeln('Tempo scaduto: il server non ha risposto.');
    exitCode = 1;
  } on StateError catch (e) {
    stderr.writeln(e.message);
    exitCode = 1;
  } finally {
    await subscription.cancel();
    await socket.close();
  }
}

/// Reads a 48 kHz WAV file and returns its samples as little-endian
/// mono float32 PCM, the format required by the protocol.
///
/// Accepts mono or stereo audio (channels are averaged, as on the
/// headset) in 16-bit PCM or 32-bit float format. Throws a
/// [FormatException] otherwise.
Uint8List readWavAsMonoFloat32(Uint8List wav) {
  final bytes = ByteData.sublistView(wav);

  String tag(int offset) => String.fromCharCodes(wav.sublist(offset, offset + 4));

  if (wav.length < 12 || tag(0) != 'RIFF' || tag(8) != 'WAVE') {
    throw const FormatException('non è un file WAV');
  }

  int? format;
  int? channels;
  int? rate;
  int? bits;
  int? dataOffset;
  int? dataLength;

  // Walk through the file chunks until the audio data.
  var position = 12;
  while (position + 8 <= wav.length) {
    final id = tag(position);
    final size = bytes.getUint32(position + 4, Endian.little);
    final body = position + 8;

    if (id == 'fmt ' && body + 16 <= wav.length) {
      format = bytes.getUint16(body, Endian.little);
      channels = bytes.getUint16(body + 2, Endian.little);
      rate = bytes.getUint32(body + 4, Endian.little);
      bits = bytes.getUint16(body + 14, Endian.little);
      // WAVE_FORMAT_EXTENSIBLE: the actual format is in the sub-format.
      if (format == 0xFFFE && size >= 26 && body + 26 <= wav.length) {
        format = bytes.getUint16(body + 24, Endian.little);
      }
    } else if (id == 'data') {
      dataOffset = body;
      dataLength = math.min(size, wav.length - body);
      break;
    }

    position = body + size + (size.isOdd ? 1 : 0);
  }

  if (format == null || channels == null || rate == null || bits == null) {
    throw const FormatException('intestazione "fmt" mancante');
  }
  if (dataOffset == null || dataLength == null) {
    throw const FormatException('dati audio mancanti');
  }
  if (rate != sampleRate) {
    throw FormatException(
      'frequenza di $rate Hz, serve $sampleRate Hz. '
      'Converti con: ffmpeg -i input -ac 1 -ar 48000 output.wav',
    );
  }
  if (channels != 1 && channels != 2) {
    throw FormatException('$channels canali: servono 1 o 2 canali');
  }

  final isPcm16 = format == 1 && bits == 16;
  final isFloat32 = format == 3 && bits == 32;
  if (!isPcm16 && !isFloat32) {
    throw const FormatException('serve PCM 16 bit oppure float 32 bit');
  }

  final bytesPerSample = bits ~/ 8;
  final frameBytes = bytesPerSample * channels;
  final frames = dataLength ~/ frameBytes;
  if (frames == 0) {
    throw const FormatException('il file non contiene audio');
  }

  final output = ByteData(frames * 4);
  for (var frame = 0; frame < frames; frame++) {
    var sum = 0.0;
    for (var channel = 0; channel < channels; channel++) {
      final offset = dataOffset + frame * frameBytes + channel * bytesPerSample;
      sum += isPcm16
          ? bytes.getInt16(offset, Endian.little) / 32768.0
          : bytes.getFloat32(offset, Endian.little);
    }

    var sample = sum / channels;
    if (!sample.isFinite) sample = 0.0;
    // The server accepts only samples between -1 and 1.
    output.setFloat32(frame * 4, sample.clamp(-1.0, 1.0).toDouble(), Endian.little);
  }

  return output.buffer.asUint8List();
}
