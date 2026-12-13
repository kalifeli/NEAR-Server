import 'dart:async';
import 'dart:typed_data';

import 'package:whisper_cpp_flutter_plus/whisper_cpp_flutter_plus.dart';

/// Streaming speech transcription with Whisper and Silero VAD.
///
/// Uses the `whisper_cpp_flutter_plus` library (whisper.cpp) on the device,
/// without remote services. The Whisper `base` and Silero VAD models are
/// downloaded on first start and then loaded from the phone's storage.
///
/// Handles one session at a time:
/// [startSession] → [addAudioChunk] (repeatedly) → [endSession],
/// or [cancelSession] after an error or a disconnection.
class WhisperTranscriber {

  WhisperEngine? _engine;

  String? _vadModelPath;

  StreamController<Float32List>? _audioController;

  WhisperStreamTask? _task;

  /// Sample rate of the audio received from the headset.
  ///
  /// The library resamples the audio to 16 kHz before transcription.
  final int sampleRate = 48000;

  /// Loads the Whisper `base` model and the Silero VAD model.
  ///
  /// Models missing from the device are downloaded first, so an Internet
  /// connection is needed only the first time.
  /// Later calls have no effect.
  Future<void> initialize() async{

    if(_engine != null){
      return;
    }

    final models = WhisperModelManager();

    const descriptor = WhisperModelCatalog.base;

    try{

      var model = await models.findCatalogModel(descriptor);

      if(model == null){
        // The model is not on the device yet: download it.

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

  /// Tags each block of samples with its sample rate,
  /// in the format expected by the library.
  Stream<RecordingChunk> createRecordingChunkStream(
    Stream<Float32List> chunkStream
  ) async* {

    await for (final samples in chunkStream) {
      yield RecordingChunk(samples, sampleRate);
    }

  }



  /// Starts the streaming transcription of [chunkStream].
  ///
  /// Settings:
  /// - `updateInterval`: a new Whisper pass after at least 1 s of audio;
  /// - `windowDuration`: at most 12 s of audio per pass;
  /// - `confirmationLag`: the last 3 s of text remain provisional;
  /// - Italian language, Silero VAD enabled and suppression of tokens that
  ///   do not represent speech (for example `[Musica]`).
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

  /// Subscribes to the updates of the open session.
  ///
  /// [onUpdate] receives the confirmed and provisional text;
  /// [onError] receives recognizer errors.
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

  /// Opens a new transcription session.
  ///
  /// Throws a [StateError] if a session is already open.
  void startSession(){

    if(_task != null){
      throw StateError('Sessione Whisper già aperta');
    }

    final controller = StreamController<Float32List>(); // Each stream event is a block of float32 samples.

    try{
      final recordingChunkStream = createRecordingChunkStream(controller.stream);

      final task = transcribeStream(recordingChunkStream);

      final Future<WhisperStreamUpdate> risultatoFuturo = task.result;

      risultatoFuturo.then<void>(
        (_) {
          // The text is delivered through the updates stream.
        },
        onError: (Object error, StackTrace stackTrace){
          // The error is already reported through task.updates.
        },
      );

      _audioController = controller;
      _task = task;

    }catch(_){
      unawaited(controller.close());
      rethrow;
    }
  }

  /// Adds a block of 48 kHz mono samples to the session.
  void addAudioChunk(Float32List chunk){

    final controller = _audioController;

    if(controller == null || controller.isClosed){
      throw StateError("Audio controller non inizializzato");
    }

    controller.add(chunk);
  }

  /// Closes the audio input and waits for the final result.
  ///
  /// The library processes the audio not yet confirmed; the result
  /// contains the confirmed text of the whole session.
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

  /// Cancels the current session, if any, without producing a result.
  Future<void> cancelSession() async {
    final controller = _audioController;
    final task = _task;

    if(controller == null || task == null){
      return;
    }

    try{
      unawaited(controller.close()); // Close the input without waiting for the close to complete.
      await task.cancel();
    }finally{
    _audioController = null;
    _task = null;
    }

  }

  /// Releases the Whisper model.
  void dispose(){

    _engine?.dispose();
    _engine = null;

  }
}