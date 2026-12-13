import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:typed_data';

import 'package:ecoeye_server/server/features/asr/whisper_transcriber.dart';
import 'package:ecoeye_server/server/features/audio/pcm_decoder.dart';
import 'package:ecoeye_server/server/features/network/websocket_message.dart';
import 'package:whisper_cpp_flutter_plus/whisper_cpp_flutter_plus.dart';

/// Handles the application session with the connected client.
///
/// Interprets the messages described in `PROTOCOL_EN.md`:
/// - JSON text messages (`ping`, `audio_start`, `audio_end`);
/// - binary messages carrying 48 kHz mono float32 PCM audio samples.
///
/// Forwards the audio to [WhisperTranscriber] and sends the client
/// transcription updates (`transcription`) and the final result
/// (`transcription_final`).
///
/// Messages are processed one at a time, in order of arrival.
class WebsocketService {
  /// Audio format accepted as the content of `audio_start`.
  static const String audioFormat = 'pcm_f32le;sample_rate=48000;channels=1';

  /// Transcription service shared across sessions.
  final WhisperTranscriber transcriber;

  WebsocketService(this.transcriber);

  /// Builds a JSON message and sends it to the client.
  void sendMessage(WebSocket socket, MessageType type, String content) {
    final message = WebSocketMessage(type: type, content: content);

    final jsonMessage = message.toJson();

    developer.log('TX $jsonMessage', name: 'NEAR.WebSocket');

    socket.add(jsonMessage);
  }

  /// Handles the messages of [socket] until the connection closes.
  ///
  /// An audio session starts with `audio_start` and ends with `audio_end`.
  /// While a session is being completed, the loop awaits
  /// [WhisperTranscriber.endSession]: messages received in the meantime
  /// are processed after `transcription_final` has been sent.
  ///
  /// When the connection closes, any ongoing transcription is cancelled.
  Future<void> handleConnection(WebSocket socket) async {
    // Whether the server is accepting audio for an open session.
    bool receivingAudio = false;

    // Set when the recognizer reports an error: the session is released
    // when the next message arrives.
    bool transcriptionFailed = false;

    StreamSubscription<WhisperStreamUpdate>? transcriptionSubscription;

    try {
      await for (final frame in socket) {
        if (transcriptionFailed) {
          await transcriptionSubscription?.cancel();
          transcriptionSubscription = null;

          await transcriber.cancelSession();

          transcriptionFailed = false;
        }

        if (frame is String) {
          developer.log('RX $frame', name: 'NEAR.WebSocket');

          WebSocketMessage incomingMessage;

          try {
            incomingMessage = WebSocketMessage.fromJson(frame);
          } catch (e) {
            sendMessage(socket, MessageType.error, 'Messaggio JSON non valido');
            continue;
          }

          switch (incomingMessage.type) {
            case MessageType.ping:
              sendMessage(socket, MessageType.pong, incomingMessage.content);

            case MessageType.audioStart:
              if (receivingAudio) {
                sendMessage(
                  socket,
                  MessageType.error,
                  'ERRORE: segmento già aperto',
                );
              } else if (incomingMessage.content != audioFormat) {
                sendMessage(
                  socket,
                  MessageType.error,
                  'ERRORE: formato audio non valido',
                );
              } else {
                try {
                  transcriber.startSession();

                  transcriptionSubscription = transcriber.listenToUpdates(
                    onUpdate: (update) {
                      onWhisperOutputStreamUpdate(socket, update);
                    },
                    onError: (error, stackTrace) {
                      receivingAudio = false;
                      transcriptionFailed = true;
                      onOutputStreamError(socket, error, stackTrace);
                    },
                  );
                } catch (error) {
                  sendMessage(
                    socket,
                    MessageType.error,
                    'Impossibile avviare la trascrizione mediante Whisper : $error',
                  );

                  continue;
                }

                receivingAudio = true;

                sendMessage(socket, MessageType.ack, 'audio_start');
              }

            case MessageType.audioEnd:
              if (!receivingAudio) {
                sendMessage(
                  socket,
                  MessageType.error,
                  'ERRORE: nessun segmento aperto',
                );
              } else {
                receivingAudio = false;

                // The ack confirms the command, not the end of transcription.
                sendMessage(socket, MessageType.ack, 'audio_end');

                try {
                  final result = await transcriber.endSession();
                  if (socket.readyState == WebSocket.open) {
                    sendMessage(
                      socket,
                      MessageType.transcriptionFinal,
                      result.text,
                    );
                  }
                } catch (error, stackTrace) {
                  if (!transcriptionFailed) {
                    onOutputStreamError(socket, error, stackTrace);
                  }
                  transcriptionFailed = false;
                } finally {
                  await transcriptionSubscription?.cancel();
                  transcriptionSubscription = null;
                }
              }

            default:
              // Valid types that the client must not send
              // (pong, transcription, transcription_final, ack, error).
              sendMessage(
                socket,
                MessageType.error,
                'ERRORE: tipo di messaggio non supportato',
              );
          }
        } else if (frame is List<int>) {
          if (!receivingAudio) {
            sendMessage(
              socket,
              MessageType.error,
              'ERRORE:  segmento non iniziato',
            );
          } else {
            try {
              final samples = decodePcmFloat32(Uint8List.fromList(frame));
              transcriber.addAudioChunk(samples);
            } on FormatException catch (error) {
              // Invalid chunk or samples: the session is interrupted.
              receivingAudio = false;
              await transcriptionSubscription?.cancel();
              transcriptionSubscription = null;
              await transcriber.cancelSession();
              if (socket.readyState == WebSocket.open) {
                sendMessage(socket, MessageType.error, error.message);
              }
            }
          }
        }
      }
    } catch (e) {
      developer.log('Errore WebSocket: $e', name: 'NEAR.WebSocket');
    } finally {
      try {
        await transcriber.cancelSession();
      } finally {
        await transcriptionSubscription?.cancel();
      }

      developer.log('Client disconnesso', name: 'NEAR.WebSocket');
    }
  }

  /// Sends an intermediate transcription update to the client.
  ///
  /// The text contains the confirmed part followed by the provisional
  /// part. The library's final update is ignored: the final result is
  /// sent by [handleConnection] as `transcription_final` after
  /// [WhisperTranscriber.endSession].
  void onWhisperOutputStreamUpdate(
    WebSocket socket,
    WhisperStreamUpdate update,
  ) {
    if (update.isFinal || socket.readyState != WebSocket.open) {
      return;
    }

    developer.log(
      'audio ${update.audioDuration.inMilliseconds} ms | '
      'confermato: "${update.confirmedText}" | '
      'provvisorio: "${update.partialText}"',
      name: 'NEAR.Stream',
    );

    sendMessage(socket, MessageType.transcription, update.text);
  }

  /// Reports a recognizer error to the client, if the connection
  /// is still open.
  void onOutputStreamError(
    WebSocket socket,
    Object error,
    StackTrace stackTrace,
  ) {
    if (socket.readyState != WebSocket.open) {
      return;
    }

    sendMessage(
      socket,
      MessageType.error,
      'Errore durante la trascrizione $error',
    );
  }
}
