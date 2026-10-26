import 'package:ecoeye_server/server/features/ecoeye_server_manager.dart';
import 'package:flutter/material.dart';
import 'dart:developer' as developer;


/// Gestisce lo stato del server EcoEye per l'interfaccia Flutter.
///
/// Permette di avviare e arrestare il server attraverso
/// [EcoeyeServerManager] e notifica i widget quando lo
/// stato del server cambia.
class EcoeyeServerViewModel extends ChangeNotifier{


/// Componente responsabile dell'avvio e arresto del server.
  final EcoeyeServerManager _serverManager =EcoeyeServerManager();

  /// Indica se il server è attivo.
  bool _isServerRunning = false;

  /// Indica se è in corso un'operazione di avvio o arresto.
  bool _isWorking = false;

  /// Eventuale messaggio di errore, da visualizzare nella UI.
  String? _errorMessage = null;

  /// Porta utilizzata dal server.
  final int _port = 8080;

  /// Indirizzo IP da visualizzare nell'interfaccia.
  String _ipAddress = "ipAddress";

  // GETTER

  bool get isServerRunning => _isServerRunning;

  bool get isWorking => _isWorking;

  String get ipAddress => _ipAddress;

  int get port => _port;

  String? get errorMessage => _errorMessage;

  /// Avvia o arresta il server in base al suo stato attuale.
  ///
  /// Impedisce richieste contemporanee e notifica
  /// l'interfaccia quando lo stato viene aggiornato.
  ///
  /// Eventuali errori vengono memorizzati in [errorMessage].
  Future<void> onServerButtonClick() async {

    // Impediamo chiamate contemporanee al servizio
    if(_isWorking){
      return;
    }else{
      _isWorking = true;
    }

    try{
      if(!_isServerRunning){

        await _serverManager.startServer();
        
        _isServerRunning = true;
      
      }else{
        await _serverManager.closeServer();
        _isServerRunning = false;
      }

    }catch(e){

      _errorMessage = 'Errore: $e';

    }finally{
      _isWorking = false;

      notifyListeners();
    }

  }
}