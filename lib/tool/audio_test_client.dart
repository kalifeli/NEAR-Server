
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

Future<void> main(List<String> args) async {

  // Controlliamo che sia stato specificato l'IP dell'iPhone.
  if (args.isEmpty) {
    print('Utilizzo: dart run tool/audio_test_client.dart IP_IPHONE');
    return;
  }

  final String ipAddress = args[0];
  final String url = 'ws://$ipAddress:8080/ws';

  // Parametri del nostro audio PCM.
  const int sampleRate = 16000;
  const int durationSeconds = 3;
  const int bytesPerSample = 2;
  const int frameSize = 3200;

  // Generiamo 3 secondi di silenzio in formato PCM.
  final int totalBytes =
      sampleRate * durationSeconds * bytesPerSample;

  final Uint8List audio = Uint8List(totalBytes);

  print('Connessione a $url');

  final WebSocket socket = await WebSocket.connect(url);

  print('Connesso al server EcoEye');

  try {
    // 1. Comunichiamo l'inizio del segmento audio.
    final audioStart = {
      'type': 'audio_start',
      'content': 'pcm_s16le;sample_rate=16000;channels=1',
    };

    socket.add(jsonEncode(audioStart));

    print('TX: audio_start');

    // 2. Inviamo l'audio suddiviso in frame binari.
    int frameCount = 0;

    for (int i = 0; i < audio.length; i += frameSize) {

      final frame = audio.sublist(i, i + frameSize);

      socket.add(frame);

      frameCount++;

      print('TX: Frame $frameCount - ${frame.length} byte');
    }

    // 3. Comunichiamo la fine del segmento audio.
    final audioEnd = {
      'type': 'audio_end',
      'content': '',
    };

    socket.add(jsonEncode(audioEnd));

    print('TX: audio_end');
    print('Totale inviato: ${audio.length} byte');

    // 4. Attendiamo le risposte del server.
    int ackCount = 0;

    await for (final response in
        socket.timeout(const Duration(seconds: 10))) {

      if (response is String) {
        print('RX: $response');

        final message = jsonDecode(response);

        if (message is Map && message['type'] == 'ack') {
          ackCount++;

          if (ackCount == 2) {
            print('Test completato: ricevuti entrambi gli ACK');
            break;
          }
        }

        if (message is Map && message['type'] == 'error') {
          print('Errore segnalato dal server');
          break;
        }
      }
    }

  } on TimeoutException {
    print('Timeout: risposta del server non ricevuta');

  } finally {
    await socket.close();

    print('Connessione chiusa');
  }
}
