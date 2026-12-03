import 'dart:async';

import 'package:ecoeye_server/server/features/server_manager.dart';
import 'package:flutter/material.dart';
import 'dart:developer' as developer;
import 'dart:io';


/// Gestisce lo stato del server EcoEye per l'interfaccia Flutter.
///
/// Permette di avviare e arrestare il server attraverso
/// [ServerManager] e notifica i widget quando lo
/// stato del server cambia.
class ServerViewModel extends ChangeNotifier{


/// Componente responsabile dell'avvio e arresto del server.
  final ServerManager _serverManager =ServerManager();

  /// Indica se il server è attivo.
  bool _isServerRunning = false;

  /// Indica se è in corso un'operazione di avvio o arresto.
  bool _isWorking = false;

  /// Eventuale messaggio di errore, da visualizzare nella UI.
  String? _errorMessage;

  /// Porta utilizzata dal server.
  final int _port = 8080;

  /// Indirizzo IP da visualizzare nell'interfaccia.
  String? _ipAddress;

  bool _isClientConnected = false;

  StreamSubscription<bool>? _connectionSub;

  // GETTER

  bool get isServerRunning => _isServerRunning;

  bool get isWorking => _isWorking;

  String? get ipAddress => _ipAddress;

  int get port => _port;

  String? get errorMessage => _errorMessage;

  bool get isClientConnected => _isClientConnected;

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

        await refreshIpAddress();

      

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

  Future<void> refreshIpAddress() async {
    String? newIpAddress;
    try{
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4
      );

      // DEBUG: elenca tutte le interfacce viste dal dispositivo
      for(final i in interfaces){
        developer.log('[IP] ${i.name}: ${i.addresses.map((a) => a.address).join(', ')}');
      }

      for(final interface in interfaces){
        if(interface.name.startsWith('bridge') || interface.name == 'en0' || interface.name == 'wlan0'){
          if(interface.addresses.isNotEmpty){
            newIpAddress = interface.addresses.first.address;
          }
          break;
        }
      }

    }catch(e){
      developer.log('Errore nel recupero indirizzo IP: $e');
    }

    if(_ipAddress != newIpAddress){
            _ipAddress = newIpAddress;
            notifyListeners();
          }
  }

  void sendTestTranscription() {
    final sent = _serverManager.sendTranscription('Trascrizione di prova');
    _errorMessage = sent ? null : 'Nessun client connesso';
    notifyListeners();
  }

  ServerViewModel() {
    _connectionSub = _serverManager.clientConnection.listen((connected) {
      _isClientConnected = connected;
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _connectionSub?.cancel();
    super.dispose();
  }
}