import 'dart:io';
import 'dart:developer' as developer;

import 'package:ecoeye_server/server/features/asr/whisper_transcriber.dart';
import 'package:ecoeye_server/server/features/network/websocket_module.dart';


/// Gestisce l'avvio e l'arresto del server HTTP di EcoEye.
///
/// Il server ascolta sulla porta 8080 e inoltra le richieste
/// HTTP a [WebsocketModule], che gestisce le connessioni
/// WebSocket sull'endpoint `/ws`.
class ServerManager {

  /// Server HTTP attualmente attivo.
  ///
  /// Vale `null` quando il server non è avviato.
  HttpServer? server;

  /// Modulo responsabile della gestione delle connessioni WebSocket.
  late final WebsocketModule websocketModule;

  final WhisperTranscriber transcriber = WhisperTranscriber();

  ServerManager(){
    websocketModule = WebsocketModule(transcriber);
  }

  Stream<bool> get clientConnection => websocketModule.connectionStream;

  
  /// Avvia il server HTTP sulla porta 8080.
  ///
  /// Se il server è già attivo, il metodo termina senza
  /// avviare una nuova istanza.
  ///
  /// Le richieste ricevute vengono inoltrate al modulo WebSocket.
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

  /// Arresta il server HTTP e chiude il client WebSocket.
  ///
  /// Se il server non è attivo, il metodo termina
  /// senza eseguire alcuna operazione.
  ///
  /// Al termine, il riferimento al server viene
  /// riportato a `null`.
  /// Invia una trascrizione al client WebSocket connesso.
  ///
  /// Restituisce `false` se nessun client è connesso.
  bool sendTranscription(String text) {
    return websocketModule.sendTranscription(text);
  }

  Future<void> closeServer() async {
    if(server == null){
      return;
    }

    try{

      //chiusra del server
      await server!.close(force: true);

      //chiusura della connessione stabilita con il client
      await websocketModule.closeClient();

    }catch(e){
      developer.log('Errore nella chiusura del server $e');
    }finally{
      server = null;
      developer.log('EcoEye: Server arrestato');
    }
  }
}