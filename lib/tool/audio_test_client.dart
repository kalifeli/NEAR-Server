
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

Future<void> main(List<String> args) async {

  // 1. Controlliamo gli argomenti ricevuti.
  if (args.length < 2) {
    print('Utilizzo: dart run tool/audio_test_client.dart IP FILE_PCM');
    return;
  }

  final String ipAddress = args[0];
  final String audioPath = args[1];
  final String url = 'ws://$ipAddress:8080/ws';

  // 2. Leggiamo il file audio dal disco.
  final File audioFile = File(audioPath);

  if (!await audioFile.exists()) {
    print('Errore: file audio non trovato.');
    return;
  }

  final Uint8List audio = await audioFile.readAsBytes();

  // 3. Verifichiamo che il file sia valido.
  const int maxSegmentBytes = 960000;
  const int frameSize = 3200;

  if (audio.isEmpty ||
      audio.length.isOdd ||
      audio.length > maxSegmentBytes) {
    print('Errore: dimensione audio non valida.');
    return;
  }

  final double duration = audio.length / 32000.0;

  print('File audio: $audioPath');
  print('Dimensione: ${audio.length} byte');
  print('Durata: $duration secondi');

  // 4. Apriamo la connessione WebSocket.
  print('Connessione a $url');

  final WebSocket socket = await WebSocket.connect(url);

  print('Connesso al server EcoEye');

  try {

    // 5. Inviamo AUDIO_START.
    final audioStart = {
      'type': 'audio_start',
      'content': 'pcm_s16le;sample_rate=16000;channels=1',
    };

    socket.add(jsonEncode(audioStart));

    print('TX: audio_start');

    // 6. Inviamo i dati audio come frame binari.
    int frameCount = 0;

    for (int i = 0; i < audio.length; i += frameSize) {

      int end = i + frameSize;

      if (end > audio.length) {
        end = audio.length;
      }

      final frame = audio.sublist(i, end);

      socket.add(frame);

      frameCount++;

      print('TX: Frame $frameCount - ${frame.length} byte');
    }

    // 7. Inviamo AUDIO_END.
    final audioEnd = {
      'type': 'audio_end',
      'content': '',
    };

    socket.add(jsonEncode(audioEnd));

    print('TX: audio_end');
    print('Totale inviato: ${audio.length} byte');

    // 8. Attendiamo gli ACK del server.
    int ackCount = 0;

    await for (final response in
        socket.timeout(const Duration(seconds: 10))) {

      if (response is String) {

        print('RX: $response');

        final message = jsonDecode(response);

        if (message is Map && message['type'] == 'ack') {
          ackCount++;

          if (ackCount == 2) {
            print('Test completato correttamente!');
            break;
          }
        }

        if (message is Map && message['type'] == 'error') {
          print('Errore segnalato dal server.');
          break;
        }
      }
    }

  } on TimeoutException {
    print('Timeout: risposta del server non ricevuta.');

  } finally {
    await socket.close();

    print('Connessione chiusa');
  }
}
