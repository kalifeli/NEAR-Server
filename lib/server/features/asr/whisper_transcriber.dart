import 'dart:async';
import 'dart:typed_data';

import 'package:whisper_cpp_flutter_plus/whisper_cpp_flutter_plus.dart';


class WhisperTranscriber {

  WhisperEngine? _engine;

  String? _vadModelPath;

  StreamController<Float32List>? _audioController;

  WhisperStreamTask? _task;

  final int sampleRate = 48000;

  Future<void> initialize() async{

    if(_engine != null){
      return;
    }

    final models = WhisperModelManager();
/*
    const descriptor = WhisperModelDescriptor(
      id: 'small',
      fileName: 'ggml-small.bin',
      url: 'https://huggingface.co/ggerganov/whisper.cpp/'
          'resolve/main/ggml-small.bin',
      sha256:
          '1be3a9b2063867b937e64e2ec7483364a79917e157fa98c5d94b5c1fffea987b',
      approximateBytes: 487601967,
      languageScope: WhisperModelLanguageScope.multilingual,
      purpose: WhisperModelPurpose.transcription,
    );
*/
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

      const vadDescriptor = WhisperModelCatalog.sileroVad;

      var vadModel = await models.findCatalogModel(vadDescriptor);

      if (vadModel == null) {
        await models.downloadCatalogModel(vadDescriptor).drain<void>();
        vadModel = await models.findCatalogModel(vadDescriptor);
      }

      if (vadModel == null) {
        throw StateError('Modello VAD non disponibile');
      }

      _vadModelPath = vadModel.path;

      _engine = await WhisperEngine.load(model.path);

    }finally{
      models.close();
    }
  }

  Stream<RecordingChunk> createRecordingChunkStream(
    Stream<Float32List> chunkStream
  ) async* {

    await for (final samples in chunkStream) {
      yield RecordingChunk(samples, sampleRate);
    }

  }



  WhisperStreamTask transcribeStream(Stream<RecordingChunk> chunkStream){
    final engine = _engine;
    final vadModelPath = _vadModelPath;

    if(engine == null){
      throw StateError("Whisper non inizializzato");
    }

    return engine.transcribeStream(
      chunkStream,
      config: const WhisperStreamConfig(
        updateInterval: Duration(seconds: 1),
        windowDuration: Duration(seconds: 12),
        confirmationLag: Duration(seconds: 3),
      ),
      options: TranscribeOptions(
        language: 'it',
        enableVad: true,
        vadModelPath: vadModelPath,
        suppressNonSpeechTokens: true,
        )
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

    final controller = StreamController<Float32List>(); // Possiamo immaginare un oggetto Uint8List come un Chunk flaot 32. Ogni evento dello stream è quindi un chunk audio

    try{
      final recordingChunkStream = createRecordingChunkStream(controller.stream);

      final task = transcribeStream(recordingChunkStream);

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

  void addAudioChunk(Float32List chunk){

    final controller = _audioController;

    if(controller == null || controller.isClosed){
      throw StateError("Audio controller non inizializzato");
    }

    controller.add(chunk);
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