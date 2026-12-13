import 'dart:convert';

/// Message types of the application protocol (see `PROTOCOL_EN.md`).
///
/// [jsonValue] is the value of the `type` field in the JSON.
enum MessageType {
  ping('ping'),
  pong('pong'),
  audioStart('audio_start'),
  audioEnd('audio_end'),
  transcription('transcription'),
  transcriptionFinal('transcription_final'),
  ack('ack'),
  error('error');

  const MessageType(this.jsonValue);

  final String jsonValue;
}

/// Text message of the protocol: `{"type": ..., "content": ...}`.
class WebSocketMessage {
  final MessageType type;
  final String content;

  WebSocketMessage({
    required this.type,
    required this.content
    });

  /// Serializes the message to JSON.
  String toJson(){
    return jsonEncode({
      'type': type.jsonValue,
      'content': content
    });
  }

  /// Parses a JSON message received from the client.
  ///
  /// Throws a [FormatException] if the JSON is invalid, if `type` or
  /// `content` are not strings, or if `type` is not a known type.
  static WebSocketMessage fromJson(String jsonString){
    final data = jsonDecode(jsonString);

    if(data is! Map || data['type'] is! String || data['content'] is! String){
      throw FormatException('Messaggio JSON non valido');
    }

    for(final type in MessageType.values){
      if(type.jsonValue == data['type']){
        return WebSocketMessage(
          type: type,
          content: data['content']
          );
      }
    }
    throw FormatException('Tipo di messaggio non valido');
  }

}