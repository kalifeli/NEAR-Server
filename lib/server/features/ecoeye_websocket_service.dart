import 'dart:ffi';

import 'package:ecoeye_server/server/features/websocket_message.dart';
import 'dart:io';
import 'dart:developer' as developer;

class EcoeyeWebsocketService {
  static const String audioFormat = 'pcm_s16le;sample_rate=16000;channels=1';

  // R = f_s * b/8 * T * C = 16000 * 2 * 30 * 1 -> segmento massimo pari a 30 s
  static const int maxSegmentBytes = 960000;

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

    final audioBuffer = BytesBuilder();

    try{
      await for(final frame in socket){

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

            case MessageType.pong:
              sendMessage(
                socket, 
                MessageType.ping, 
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
                audioBuffer.clear();
                receivingAudio = true;

                developer.log('EcoEye: inizio segmento');

                sendMessage(
                  socket, 
                  MessageType.ack, 
                  'audio_start'
                  );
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

                final pcmBytes = audioBuffer.takeBytes();
                final duration = pcmBytes.length/3200;
              

                if(pcmBytes.isEmpty || pcmBytes.length.isOdd){
                  sendMessage(
                    socket, 
                    MessageType.error, 
                    'ERRORE: segmento PCM non valido'
                    );
                }else{

                  developer.log('[Websocket] AUDIO COMPLETATO : ${pcmBytes.length}, $duration secondi');

                  sendMessage(
                    socket, 
                    MessageType.ack, 
                    'audio_end'
                    );
                }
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

          final List<int> bytes = frame.cast<int>();

          if(!receivingAudio){
            sendMessage(
              socket, 
              MessageType.error, 
              'ERRORE:  segmento non iniziato'
              );
          }else if(bytes.length > maxSegmentBytes - audioBuffer.length) {
            receivingAudio = false;
            audioBuffer.clear();

            sendMessage(
              socket, 
              MessageType.error, 
              'AUDIO_SEGMENT_TOO_LARGE'
              );
          }else{
            audioBuffer.add(bytes);
          }

        }
      }
    }catch(e){
      developer.log('Errore WebSocket $e');
    }finally{
      audioBuffer.clear();
      developer.log('EcoEye: client disconnesso');
    }
  }
}