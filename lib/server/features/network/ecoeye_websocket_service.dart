import 'dart:async';
import 'dart:typed_data';

import 'package:ecoeye_server/server/features/asr/whisper_transcriber.dart';
import 'package:ecoeye_server/server/features/audio/pcm_decoder.dart';
import 'package:ecoeye_server/server/features/network/websocket_message.dart';
import 'package:ecoeye_server/server/features/sound_recognition/sound_classifier.dart';
import 'dart:io';
import 'dart:developer' as developer;

import 'package:whisper_cpp_flutter_plus/whisper_cpp_flutter_plus.dart';

class EcoeyeWebsocketService {
  static const String audioFormat = 'pcm_f32le;sample_rate=48000;channels=1';

  // R = f_s * b/8 * T * C = 16000 * 4 * 30 * 1 -> segmento massimo pari a 30 s
  static const int maxSegmentBytes = 1920000;

  final WhisperTranscriber transcriber;

  final SoundClassifier soundClassifier = SoundClassifier();

  EcoeyeWebsocketService(this.transcriber);

  ///
  ///Costruisce e invia un messaggio JSON al client
  ///

  void sendMessage(
    WebSocket socket,
    MessageType type, 
    String content
    ){
      final message = WebSocketMessage(
        type: type, 
        content: content
        );

      final jsonMessage = message.toJson();

      developer.log('[Messaggio WebSocket] $jsonMessage');

      socket.add(jsonMessage);
  }

  Future<void> handleConnection(WebSocket socket) async {

    bool receivingAudio = false;
    bool transcriptionFailed = false;

    StreamSubscription<WhisperStreamUpdate>? transcriptionSubscription;

    try{
      await for(final frame in socket){

        if(transcriptionFailed){

          await transcriptionSubscription?.cancel();
          transcriptionSubscription = null;

          await transcriber.cancelSession();

          transcriptionFailed = false;

        }

        if(frame is String){
          WebSocketMessage incomingMessage;

          developer.log('[Websocket frame] $frame');

          try{
             incomingMessage = WebSocketMessage.fromJson(frame);
          }catch(e) {
            sendMessage(
              socket, 
              MessageType.error, 
              'Messaggio JSON non valido'
              );
              continue;
          }

          switch(incomingMessage.type){
            case MessageType.ping:
              sendMessage(
                socket, 
                MessageType.pong, 
                incomingMessage.content
                ); 
            case MessageType.audioStart:

              if(receivingAudio){
                sendMessage(
                  socket, 
                  MessageType.error, 
                  'ERRORE: segmento già aperto');
              }else if(incomingMessage.content != audioFormat){
                sendMessage(
                  socket, 
                  MessageType.error, 
                  'ERRORE: formato audio non valido'
                  );
              }else{

                try{

                  transcriber.startSession();

                  transcriptionSubscription = transcriber.listenToUpdates(
                    onUpdate: (update){
                      onWhisperOutputStreamUpdate(socket, update);
                    }, 
                    onError: (error, stackTrace){
                      receivingAudio = false;
                      transcriptionFailed = true;
                      onOutputStreamError(socket, error, stackTrace);
                    }
                  );



                }catch(error){

                  sendMessage(socket, MessageType.error, "Impossibile avviare la trascrizione mediante Whisper : $error" );

                  continue;
                }

                receivingAudio = true;

                sendMessage(
                  socket, 
                  MessageType.ack, 
                  'audio_start'
                );

                developer.log('[WebSocket Service]: audio start ricevuto + inizio sessione whisper + ack inviato');
              }
            case MessageType.audioEnd:

              if(!receivingAudio){
                sendMessage(
                  socket, 
                  MessageType.error, 
                  'ERRORE: nessun segmento aperto'
                  );
              }else{

                receivingAudio = false;

                sendMessage(
                  socket, 
                  MessageType.ack, 
                  'audio_end'
                  );

                await transcriber.endSession();
              }


            default: 
              sendMessage(
                socket, 
                MessageType.error, 
                'ERRORE: tipo di messaggio non supportato'
                );
          }
        }else if(frame is List<int>){

          developer.log('[WebSocket] RX AUDIO: ${frame.length} byte',);
  
          if(!receivingAudio){
            sendMessage(
              socket, 
              MessageType.error, 
              'ERRORE:  segmento non iniziato'
              );
          }else if (frame.isEmpty || frame.length % 4 != 0){

            receivingAudio = false;

            sendMessage(
              socket,
              MessageType.error, 
              "ERRORE: inviato frame vuoto o non valido"
            );

            await transcriptionSubscription?.cancel();
            transcriptionSubscription = null;

            await transcriber.cancelSession();
          }
          else{

            final bytes = Uint8List.fromList(frame);

            final samples = decodePcmFloat32(bytes);

            transcriber.addAudioChunk(samples);
          }

        }
      }
    }catch(e){
      developer.log('Errore WebSocket $e');
    }finally{
      
      try{
        await transcriber.cancelSession();
      }finally{
        await transcriptionSubscription?.cancel();
      }

      developer.log('EcoEye: client disconnesso');
    }
  }

  void onWhisperOutputStreamUpdate(WebSocket socket, WhisperStreamUpdate update){

    if(socket.readyState != WebSocket.open){
      return;
    }

    final MessageType messageType = update.isFinal ? MessageType.transcriptionFinal : MessageType.transcription;  

    sendMessage(
      socket, 
      messageType, 
      update.text
      );
  }

  void onOutputStreamError(WebSocket socket, Object error, StackTrace stackTrace){
    if(socket.readyState != WebSocket.open){
      return;
    }

    sendMessage(
      socket, 
      MessageType.error, 
      "Errore durante la trascrizione $error"
      );
  }

  void onYamnetOutputStreamUpdate(WebSocket socket, WhisperStreamUpdate update){

    if(socket.readyState != WebSocket.open){
      return;
    }

    final MessageType messageType = update.isFinal ? MessageType.transcriptionFinal : MessageType.transcription;  

    sendMessage(
      socket, 
      messageType, 
      update.text
      );
  }
}