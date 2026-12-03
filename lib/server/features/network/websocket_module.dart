import 'dart:async';
import 'dart:io';
import 'package:ecoeye_server/server/features/asr/whisper_transcriber.dart';

import 'websocket_service.dart';
import 'websocket_message.dart';
import 'dart:developer' as developer;


/// Gestisce le richieste di connessione WebSocket al server EcoEye.
///
/// Verifica che le richieste HTTP siano dirette all'endpoint `/ws`
/// e che siano valide richieste di upgrade WebSocket.
///
/// Consente la connessione di un solo client alla volta.
/// Una volta stabilita la connessione, delega la gestione dei
/// messaggi a [WebsocketService].
class WebsocketModule {

  /// Servizio responsabile della gestione dei messaggi WebSocket.
  final WebsocketService ecoeyeWebsocketService;

  WebsocketModule(WhisperTranscriber transcriber) : ecoeyeWebsocketService = WebsocketService(transcriber);

  /// Connessione WebSocket attiva.
  ///
  /// Vale `null` quando nessun client è connesso.
  WebSocket? client;

  /// Indica se è in corso l'apertura o la gestione di una connessione.
  ///
  /// Impedisce l'accettazione di richieste contemporanee.
  bool connecting = false;

  final _connectionController = StreamController<bool>.broadcast();

  Stream<bool> get connectionStream => _connectionController.stream;

  /// Gestisce una richiesta HTTP in ingresso.
  ///
  /// Verifica che [request] sia diretta all'endpoint `/ws`
  /// e che rappresenti una richiesta valida di upgrade WebSocket.
  ///
  /// Restituisce i seguenti codici HTTP in caso di rifiuto:
  /// - `404 Not Found`: endpoint non valido.
  /// - `400 Bad Request`: richiesta WebSocket non valida.
  /// - `503 Service Unavailable`: client già connesso o in connessione.
  ///
  /// Se la richiesta viene accettata, stabilisce una connessione
  /// WebSocket e la affida a [WebsocketService.handleConnection].
  ///
  /// Il metodo termina quando la gestione della connessione
  /// è conclusa, ripristinando lo stato iniziale del modulo.
  ///
  /// Eventuali eccezioni vengono registrate tramite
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

  /// Richiede la chiusura della connessione WebSocket attiva.
  ///
  /// Se nessun client è connesso, il metodo termina
  /// senza eseguire alcuna operazione.
  ///
  /// Attende il completamento della chiusura del WebSocket.
  Future<void> closeClient() async {

    await client?.close();
  }

  /// Invia un messaggio di trascrizione al client connesso.
  ///
  /// Restituisce `false` se nessun client è connesso.
  bool sendTranscription(String text) {
    final socket = client;

    if(socket == null){
      return false;
    }

    ecoeyeWebsocketService.sendMessage(
      socket,
      MessageType.transcription,
      text
      );

    return true;
  }

}