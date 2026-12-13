import 'dart:async';
import 'dart:io';
import 'package:ecoeye_server/server/features/asr/whisper_transcriber.dart';

import 'websocket_service.dart';
import 'dart:developer' as developer;


/// Handles WebSocket connection requests to the NEAR server.
///
/// Checks that HTTP requests target the `/ws` endpoint
/// and are valid WebSocket upgrade requests.
///
/// Accepts only one client at a time.
/// Once the connection is established, message handling is
/// delegated to [WebsocketService].
class WebsocketModule {

  /// Service that handles WebSocket messages.
  final WebsocketService ecoeyeWebsocketService;

  WebsocketModule(WhisperTranscriber transcriber) : ecoeyeWebsocketService = WebsocketService(transcriber);

  /// Active WebSocket connection.
  ///
  /// `null` when no client is connected.
  WebSocket? client;

  /// Whether a connection is being opened or handled.
  ///
  /// Prevents concurrent requests from being accepted.
  bool connecting = false;

  final _connectionController = StreamController<bool>.broadcast();

  /// Emits `true` when a client connects and `false` when it disconnects.
  Stream<bool> get connectionStream => _connectionController.stream;

  /// Handles an incoming HTTP request.
  ///
  /// Checks that [request] targets the `/ws` endpoint
  /// and is a valid WebSocket upgrade request.
  ///
  /// Rejected requests receive the following HTTP status codes:
  /// - `404 Not Found`: invalid endpoint.
  /// - `400 Bad Request`: invalid WebSocket request.
  /// - `503 Service Unavailable`: a client is already connected or connecting.
  ///
  /// If the request is accepted, it opens a WebSocket connection
  /// and hands it to [WebsocketService.handleConnection].
  ///
  /// The method returns when the connection has been handled,
  /// restoring the initial state of the module.
  ///
  /// Exceptions are logged with
  /// [developer.log].
  Future<void> handleConnection(HttpRequest request) async {

    if(request.uri.path != '/ws'){

      request.response.statusCode = HttpStatus.notFound;

      await request.response.close();

      return;
    }

    if(!WebSocketTransformer.isUpgradeRequest(request)){
      request.response.statusCode = HttpStatus.badRequest;

      await request.response.close();

      return;
    }

    if(client != null || connecting){
      request.response.statusCode = HttpStatus.serviceUnavailable;

      await request.response.close();

      return;
    }

    connecting = true;

    try{

      final socket = await WebSocketTransformer.upgrade(request);

      client = socket;

      _connectionController.add(true);

      await ecoeyeWebsocketService.handleConnection(socket);

    }catch(e){
      developer.log('Errore connessione: $e');
    }finally{
      client = null;

      _connectionController.add(false);

      connecting = false;
    }

  }

  /// Requests the closure of the active WebSocket connection.
  ///
  /// If no client is connected, the method returns
  /// without doing anything.
  ///
  /// Waits until the WebSocket has been closed.
  Future<void> closeClient() async {

    await client?.close();
  }

}