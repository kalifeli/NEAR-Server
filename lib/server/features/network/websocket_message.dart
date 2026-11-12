import 'dart:convert';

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

class WebSocketMessage {
  final MessageType type;
  final String content;

  WebSocketMessage({
    required this.type,
    required this.content
    });

  String toJson(){
    return jsonEncode({
      'type': type.jsonValue,
      'content': content
    });
  }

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