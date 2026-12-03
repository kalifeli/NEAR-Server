import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ecoeye_server/server/features/asr/whisper_transcriber.dart';
import 'package:ecoeye_server/server/features/network/websocket_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whisper_cpp_flutter_plus/whisper_cpp_flutter_plus.dart';

void main() {
  test('sends one complete final after the live updates', () async {
    final socket = _TestSocket();
    final transcriber = _TestTranscriber();
    final connection = WebsocketService(transcriber).handleConnection(socket);

    socket.receive('audio_start', WebsocketService.audioFormat);
    expect(await socket.output.moveNext(), isTrue);
    expect(jsonDecode(socket.output.current), {
      'type': 'ack', 'content': 'audio_start',
    });

    socket.input.add(Uint8List(4));
    expect(await socket.output.moveNext(), isTrue);
    expect(jsonDecode(socket.output.current), {
      'type': 'transcription', 'content': 'Prima parte',
    });

    socket.receive('audio_end', '');
    expect(await socket.output.moveNext(), isTrue);
    expect(jsonDecode(socket.output.current), {
      'type': 'ack', 'content': 'audio_end',
    });
    expect(await socket.output.moveNext(), isTrue);
    expect(jsonDecode(socket.output.current), {
      'type': 'transcription_final', 'content': 'Prima parte e ultima parte',
    });

    await socket.input.close();
    await connection;
    unawaited(socket.sent.close());
    expect(await socket.output.moveNext(), isFalse);
  });
}

class _TestSocket extends Stream<dynamic> implements WebSocket {
  final input = StreamController<dynamic>();
  final sent = StreamController<String>();
  late final output = StreamIterator(sent.stream);

  @override
  int get readyState => WebSocket.open;

  @override
  void add(dynamic data) => sent.add(data as String);

  void receive(String type, String content) {
    input.add(jsonEncode({'type': type, 'content': content}));
  }

  @override
  StreamSubscription<dynamic> listen(void Function(dynamic)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => input.stream.listen(
    onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestTranscriber extends WhisperTranscriber {
  final updates = StreamController<WhisperStreamUpdate>();

  @override
  void startSession() {}

  @override
  StreamSubscription<WhisperStreamUpdate> listenToUpdates({
    required void Function(WhisperStreamUpdate) onUpdate,
    required void Function(Object, StackTrace) onError,
  }) => updates.stream.listen(onUpdate, onError: onError);

  @override
  void addAudioChunk(Float32List chunk) {
    updates.add(_update('Prima parte', isFinal: false));
  }

  @override
  Future<WhisperStreamUpdate> endSession() async {
    updates.add(_update('Ultima parte', isFinal: true));
    await updates.close();
    return _update('Prima parte e ultima parte', isFinal: true);
  }

  @override
  Future<void> cancelSession() async {}

  WhisperStreamUpdate _update(String text, {required bool isFinal}) =>
      WhisperStreamUpdate(
        confirmedText: isFinal ? text : '',
        partialText: isFinal ? '' : text,
        confirmedSegments: const [],
        partialSegments: const [],
        audioDuration: const Duration(seconds: 1),
        isFinal: isFinal,
      );
}
