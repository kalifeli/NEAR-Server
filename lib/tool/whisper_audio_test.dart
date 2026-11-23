import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:ecoeye_server/server/features/audio/pcm_decoder.dart';
import 'package:flutter/services.dart';
import 'package:whisper_cpp_flutter_plus/whisper_cpp_flutter_plus.dart';

import 'package:ecoeye_server/server/features/asr/whisper_transcriber.dart';

Future<String> runWhisperAudioTest({
  required void Function(String) onStatus,
  required void Function(String) onText,
}) async {
  final transcriber = WhisperTranscriber();

  StreamSubscription<WhisperStreamUpdate>? subscription;
  Object? streamError;

  try {
    onStatus('Lettura dell’audio…');

    final asset = await rootBundle.load('assets/audio/prova.wav');
    final wavBytes = Uint8List.sublistView(asset);
    final samples = WhisperAudio.decodeWav(wavBytes);

    if (samples.isEmpty || samples.length > 16000 * 30) {
      throw FormatException(
        'Usa un audio non vuoto di durata massima pari a 30 secondi.',
      );
    }

    for (final sample in samples) {
      if (!sample.isFinite || sample < -1.0 || sample > 1.0) {
        throw FormatException('Il WAV contiene campioni non validi.');
      }
    }

    onStatus('Preparazione di Whisper: download se necessario…');
    await transcriber.initialize();

    onStatus('Modello caricato. Apertura della sessione…');

    transcriber.startSession();

    subscription = transcriber.listenToUpdates(
      onUpdate: (update) {
        onText(update.text);
      },
      onError: (error, stackTrace) {
        streamError = error;
      },
    );

    onStatus('Invio dell’audio a Whisper…');

    // 1600 campioni a 16 kHz corrispondono a 100 millisecondi.
    const chunkSamples = 1600;

    for (int start = 0; start < samples.length; start += chunkSamples) {
      final error = streamError;

      if (error != null) {
        throw error;
      }

      final end = min(start + chunkSamples, samples.length);
      final count = end - start;

      final bytes = Uint8List(count * 4);
      final data = ByteData.sublistView(bytes);

      for (int i = 0; i < count; i++) {
        data.setFloat32(
          i * 4,
          samples[start + i],
          Endian.little,
        );
      }

      transcriber.addAudioChunk(decodePcmFloat32(bytes));

      // Simula l'arrivo progressivo dell'audio.
      await Future<void>.delayed(
        Duration(microseconds: count * 1000000 ~/ 16000),
      );
    }

    onStatus('Completamento della trascrizione…');

    final result = await transcriber.endSession();

    onStatus('Risultato finale ricevuto.');

    return result.text;
  } finally {
    onStatus('Pulizia delle risorse…');

    try {
      await transcriber.cancelSession();
    } finally {
      await subscription?.cancel();
      transcriber.dispose();
    }

    onStatus('Risorse liberate.');
  }
}