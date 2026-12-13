import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'dart:developer' as developer;

/// Sound event recognition with YAMNet (TensorFlow Lite).
///
/// **Not used by the server yet**: a prototype for future work, in which
/// the interface could also report environmental sounds
/// (for example a doorbell or an alarm). The model and its labels
/// are in the `assets/models/` assets.
class SoundClassifier {

  Interpreter? _interpreter;

  List<String> _labels = [];

  final windowSize = 15600;

  Stream<Float32List>? _audioStream;

  StreamController<Float32List>? _inputStreamController;

  Stream<({String label, double score})>? _outputStream;

  StreamController<({String label, double score})>? _outputStreamController;



  Future<void> initialize() async {

    if(_interpreter != null){
      return;
    }

    _interpreter = await Interpreter.fromAsset('assets/models/yamnet.tflite');

    // Get the first input tensor.
    Tensor _inputTensor= _interpreter!.getInputTensor(0);

    // Get the first output tensor.
    Tensor _outputTensor = _interpreter!.getOutputTensor(0);

    _labels = await loadLabels();
  }

  void testSilence(){

    const length = 15600;

    final samples = Float32List(length);

    final result = classify(samples);

    developer.log('[Evento sonoro] ${result.label}, [Punteggio] ${result.score}');
  }

  int findMax(List<double> punteggi){

    double maxValue = punteggi[0];
    int bestIndex = 0;

    for(int i = 1; i < punteggi.length; i++){
      
      if(punteggi[i] > maxValue){
        maxValue = punteggi[i];
      
        bestIndex = i;
      }
    }

    return bestIndex;

  } 
  
  Future<List<String>> loadLabels() async {
    final labelsText = await rootBundle.loadString('assets/models/yamnet_label_list.txt');

    List<String> labelsList = LineSplitter().convert(labelsText);

    return labelsList;

  }

  ({String label, double score}) classify(Float32List samples){

    if(samples.length != 15600){
      throw ArgumentError('lunghezza lista non valida');
    }

    final List<double> inputTensor = List.filled(521, 0);

    final List<List<double>> outputTensor = [inputTensor];

    final interpreter = _interpreter;

    interpreter!.run(samples, outputTensor);

    final bestIndex = findMax(outputTensor[0]);

    final labels = _labels;

    String eventoSonoro = labels[bestIndex];
    double punteggioEvento = outputTensor[0][bestIndex];

    developer.log("[Evento] $eventoSonoro, [Punteggio] $punteggioEvento");

    return (label: eventoSonoro, score: punteggioEvento);
  }

  Stream<Float32List> prepareAudioForYAMNet(Stream<Float32List> chunkStream) async*{

    int sampleCounter = 0;

    Float32List window = Float32List(windowSize);

    await for(final chunk in chunkStream){
      for(final sample in chunk){

        window[sampleCounter] = sample;

        sampleCounter++;

        if(sampleCounter == windowSize){
          yield window;

          window = Float32List(windowSize);

          sampleCounter = 0;
        }
      }
    }

  }

  void startSession(){

    if(_inputStreamController != null){
      throw StateError('sessione di riconosicmento eventi sonori già avviata!');
    }

    if(_labels.isEmpty || _interpreter == null){
      throw StateError('Servizio di ricoscimento eventi sonori non inizializzato');
    }

    final inputStreamController = StreamController<Float32List>();

    final Stream<Float32List> audioStream = prepareAudioForYAMNet(inputStreamController.stream);

    final outputStreamController = StreamController<({String label, double score})>();

    final Stream<({String label, double score})> outputStream = outputStreamController.stream;
    
    _audioStream = audioStream;

    _inputStreamController = inputStreamController;

    _outputStreamController = outputStreamController;

    _outputStream = outputStream;

  }
/*
  StreamSubscription<Float32List> listenToUpdates({
    required void Function(
      ({String label, int score}) result
      ) onUpdate,
    required void Function(Object, StackTrace) onError,
  }){

    final audioStream = _audioStream;

    if (audioStream == null) {
      throw StateError('Nessuna sessione audio aperta');
    }

    final updates = audioStream.map(classify);

    return audioStream.listen(
      onUpdate,
      onError:  onError
    );

  }
  */


  void addAudioChunk(Float32List chunk){

    final controller = _inputStreamController;

    if(controller == null || controller.isClosed){
      throw StateError("controller non inizializzato");
    }

    controller.add(chunk);

  }

  void endSession() async{
    final controller = _inputStreamController;

    if(controller == null || controller.isClosed){
      throw StateError("Nessuna sessione di riconoscimento audio aperta da terminare");
    }

    try{
      await controller.close();

    }finally{
      _inputStreamController = null;
    }
  }

  void cancelSession() {
    final controller = _inputStreamController;

    if(controller == null || controller.isClosed){
      throw StateError("Nessuna sessione di riconoscimento audio aperta da terminare");
    }

    try{
      unawaited(controller.close()); 

    }finally{
      _inputStreamController = null;
    }

  }

  void onAudioWindow(Float32List window){

    final outputStreamController = _outputStreamController;

    if(outputStreamController == null || outputStreamController.isClosed ){
      throw StateError('Controller di uscita non disponibile');
    }

    try{

      final result = classify(window);

      outputStreamController.add(result);

    }catch (error){
      outputStreamController.addError(error);
    }

  }






}