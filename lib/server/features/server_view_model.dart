import 'dart:async';

import 'package:ecoeye_server/server/features/server_manager.dart';
import 'package:flutter/material.dart';
import 'dart:developer' as developer;
import 'dart:io';


/// Holds the server state for the Flutter user interface.
///
/// Starts and stops the server through [ServerManager]
/// and notifies the widgets when the server state
/// changes.
class ServerViewModel extends ChangeNotifier{


/// Component that starts and stops the server.
  final ServerManager _serverManager =ServerManager();

  /// Whether the server is running.
  bool _isServerRunning = false;

  /// Whether a start or stop operation is in progress.
  bool _isWorking = false;

  /// Error message to show in the UI, if any.
  String? _errorMessage;

  /// Port used by the server.
  final int _port = 8080;

  /// IP address shown in the interface.
  String? _ipAddress;

  bool _isClientConnected = false;

  StreamSubscription<bool>? _connectionSub;

  // Getters

  bool get isServerRunning => _isServerRunning;

  bool get isWorking => _isWorking;

  String? get ipAddress => _ipAddress;

  int get port => _port;

  String? get errorMessage => _errorMessage;

  bool get isClientConnected => _isClientConnected;

  /// Starts or stops the server depending on its current state.
  ///
  /// Prevents concurrent requests and notifies
  /// the interface when the state is updated.
  ///
  /// Errors are stored in [errorMessage].
  Future<void> onServerButtonClick() async {

    // Prevent concurrent calls to the service.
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

  /// Updates the IPv4 address shown in the interface.
  ///
  /// Uses the hotspot interface (`bridge*`) or the Wi-Fi interface
  /// (`en0` on iOS, `wlan0` on Android).
  Future<void> refreshIpAddress() async {
    String? newIpAddress;
    try{
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4
      );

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