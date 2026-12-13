import 'dart:io';
import 'dart:developer' as developer;

import 'package:ecoeye_server/server/features/asr/whisper_transcriber.dart';
import 'package:ecoeye_server/server/features/network/websocket_module.dart';


/// Starts and stops the HTTP server of NEAR.
///
/// The server listens on port 8080 and forwards HTTP requests
/// to [WebsocketModule], which handles WebSocket connections
/// on the `/ws` endpoint.
class ServerManager {

  /// HTTP server currently running.
  ///
  /// `null` when the server is not running.
  HttpServer? server;

  /// Module that handles WebSocket connections.
  late final WebsocketModule websocketModule;

  /// Transcription service shared by the connections.
  final WhisperTranscriber transcriber = WhisperTranscriber();

  ServerManager(){
    websocketModule = WebsocketModule(transcriber);
  }

  /// Client connection state (see [WebsocketModule.connectionStream]).
  Stream<bool> get clientConnection => websocketModule.connectionStream;

  
  /// Loads the transcription models and starts the HTTP server
  /// on port 8080, on all IPv4 interfaces of the phone.
  ///
  /// If the server is already running, the method returns without
  /// starting a new instance.
  ///
  /// Incoming requests are forwarded to the WebSocket module.
  Future<void> startServer() async {

    if(server != null){
      return;
    }

    await transcriber.initialize();

    server = await HttpServer.bind(
      InternetAddress.anyIPv4,
      8080,
    );

    server!.listen((request) async {
      try{

        await websocketModule.handleConnection(request);

      }catch(e){

        developer.log('Errore nella gestione della richiesta: $e');

      }
    });

    developer.log('EcoEye: Server avviato correttamente!');
  }

  /// Stops the HTTP server and closes the WebSocket client.
  ///
  /// If the server is not running, the method returns
  /// without doing anything.
  ///
  /// Afterwards, the server reference is reset
  /// to `null`.
  Future<void> closeServer() async {
    if(server == null){
      return;
    }

    try{

      // Close the server.
      await server!.close(force: true);

      // Close the connection with the client.
      await websocketModule.closeClient();

    }catch(e){
      developer.log('Errore nella chiusura del server $e');
    }finally{
      server = null;
      developer.log('EcoEye: Server arrestato');
    }
  }
}