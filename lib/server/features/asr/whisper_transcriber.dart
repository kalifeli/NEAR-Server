import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:whisper_cpp_flutter_plus/whisper_cpp_flutter_plus.dart';
import 'dart:developer' as developer;


class WhisperTranscriber {

  WhisperEngine? _engine;

  StreamController<Uint8List>? _audioController;

  WhisperStreamTask? _task;

  Future<void> initialize() async{

    if(_engine != null){
      return;
    }

    final models = WhisperModelManager();
    const descriptor = WhisperModelCatalog.base;

    try{

      var model = await models.findCatalogModel(descriptor);

      if(model == null){
        // se il modello non è in memoria, dobbiamo scaricarlo

        await models.downloadCatalogModel(descriptor).drain<void>();
        model = await models.findCatalogModel(descriptor);
      }

      if(model == null){
        throw StateError("Modello Whisper non disponibile");
      }

      _engine = await WhisperEngine.load(model.path);

    }finally{
      models.close();
    }
  }

  Float32List decodePcmFloat32(Uint8List bytes){
    if(bytes.isEmpty || bytes.length % 4 != 0){
      throw FormatException("Chunk PCM non valido");
    }

    final data = ByteData.sublistView(bytes);

    final samples = Float32List(bytes.length ~/ 4);

    for(int i = 0; i < samples.length; i++){
      // Ricostruiamo il numero associato al campione di 4 byte
      final sample = data.getFloat32(i*4, Endian.little);

      if(!sample.isFinite || sample < -1 || sample > 1){
        throw FormatException('Campione PCM non valido');
      }

      samples[i] = sample;
    }

    return samples;
  }

  Stream<RecordingChunk> decodeAudioStream(
    Stream<Uint8List> chunks
  ) async* {
    await for (final bytes in chunks){
      final samples = decodePcmFloat32(bytes);

      //produciamo il blocco richiesto da whisper
      yield RecordingChunk(samples, 16000); // yield inserisce questo oggetto nel flusso in uscita, non termina la funzione.
    }
  }


  WhisperStreamTask transcribeStream(Stream<RecordingChunk> audio){
    final engine = _engine;

    if(engine == null){
      throw StateError("Whisper non inizializzato");
    }

    return engine.transcribeStream(
      audio,
      options: const TranscribeOptions(language: 'it')
      );
  }

  StreamSubscription<WhisperStreamUpdate> listenToUpdates({
    required void Function(WhisperStreamUpdate) onUpdate,
    required void Function(Object, StackTrace) onError
  }){
    final task = _task;

    if(task == null){
      throw StateError("Nessuna sessione Whisper aperta");
    }

    Stream<WhisperStreamUpdate> aggiornamenti = task.updates;

    StreamSubscription<WhisperStreamUpdate> iscrizione = aggiornamenti.listen(
      onUpdate,
      onError: onError
    );

    return iscrizione;
  }

  void startSession(){

    if(_task != null){
      throw StateError('Sessione Whisper già aperta');
    }

    final controller = StreamController<Uint8List>(); // Possiamo immaginare un oggetto Uint8List come un Chunk flaot 32. Ogni evento dello stream è quindi un chunk audio

    try{

      final audio = decodeAudioStream(controller.stream);
      final task = transcribeStream(audio);

      final Future<WhisperStreamUpdate> risultatoFuturo = task.result;

      risultatoFuturo.then<void>(
        (_) {
          // Il testo viene gestito tramite gli aggiornamenti
        },
        onError: (Object error, StackTrace stackTrace){
          // L'errore viene già comunicato attraverso l'utilizzo di task.updates
        },
      );

      _audioController = controller;
      _task = task;

    }catch(_){
      unawaited(controller.close());
      rethrow;
    }
  }

  void addAudioChunk(Uint8List bytes){

    final controller = _audioController;

    if(controller == null || controller.isClosed){
      throw StateError("Audio controller non inizializzato");
    }

    controller.add(bytes);
  }

  Future<WhisperStreamUpdate> endSession() async{
    final controller = _audioController;
    final task = _task;

    if(controller == null || task == null || controller.isClosed){
      throw StateError('Nessuna sessione audio aperta da terminare');
    }

    try{
      await controller.close();
      return await task.result;

    } finally{
      _audioController = null;
      _task = null;
    }
  }

  Future<void> cancelSession() async {
    final controller = _audioController;
    final task = _task;

    if(controller == null || task == null){
      return;
    }

    try{
      unawaited(controller.close()); // Chiudiamo l'ingresso senza attendere il completamento della chiusura.
      await task.cancel();
    }finally{
      _audioController = null;
      _task = null;
    }

  }




  void dispose(){

    _engine?.dispose();
    _engine = null;

  }
}