import 'package:ecoeye_server/server/features/server_view_model.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

class ScreenServer extends StatefulWidget{

  const ScreenServer({super.key});

  @override
  State<StatefulWidget> createState() {
    return _ScreenServerState();
  }

}

class _ScreenServerState extends State<ScreenServer> with WidgetsBindingObserver{

  final ServerViewModel viewModel = ServerViewModel();

  bool _isTestingWhisper = false;
  String _whisperStatus = 'Prova Whisper non avviata';
  String _whisperText = '';



  @override
  void initState() {
    
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    viewModel.refreshIpAddress();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if(state == AppLifecycleState.resumed){
      viewModel.refreshIpAddress();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    viewModel.dispose();

    super.dispose();
  }



  @override
  Widget build(BuildContext context) {

    final colors = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: viewModel, 
      builder: (context, child) {

        final isServerRunning = viewModel.isServerRunning;

        return Scaffold(
          body: SafeArea(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16),

                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,

                  children: [
                    // TITOLO
                    Text(
                      'NEAR',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.bold,
                        color: colors.onPrimaryContainer,
                      ),
                    ),

                    const SizedBox(height: 36),

                    cardDispositivoCollegato(context, isServerRunning, viewModel),

                    const SizedBox(height: 32),

                    serverStatusIndicator(isServerRunning),

                    const SizedBox(height: 32),

                    serverAddressCard(context, viewModel.ipAddress, viewModel.port, isServerRunning),

                    const SizedBox(height: 32),

                    FilledButton(
                      onPressed: viewModel.isWorking 
                      ? null
                      :() {
                        viewModel.onServerButtonClick();
                      }, 
                      child: Text(
                        viewModel.isServerRunning 
                        ? 'ARRESTA SERVER' 
                        : 'AVVIA SERVER',

                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),

                      )
                    ),

                    const SizedBox(height: 24),

                    // EVENTUALE ERRORE
                    if (viewModel.errorMessage != null)
                      Padding(
                        padding: const EdgeInsets.all(16),

                        child: Text(
                          viewModel.errorMessage!,
                          style: const TextStyle(
                            color: Colors.red,
                          ),
                        ),
                      ),
                  ],
                ),
                ),
            )
            ),
        );
      },
      );
  }

  /// Visualizza una scheda dedicata a Magic Leap 2.
  ///
  /// Per ora mostra soltanto se il server è in ascolto:
  /// non verifica una connessione reale del dispositivo.
  Widget cardDispositivoCollegato(
    BuildContext context,
    bool isServerRunning,
    ServerViewModel viewModel
  ) {
    final colors = Theme.of(context).colorScheme;

    final Widget deviceIcon;
    if (viewModel.isClientConnected) {
      deviceIcon = Icon(Symbols.eyeglasses_2_sharp, size: 80, color: colors.primary);
    } else {
      deviceIcon = Icon(Symbols.eyeglasses, size: 80, color: colors.outline);
    }

    return Column(
      children: [
        Text(
          isServerRunning ? 'Server in attesa di Magic Leap 2' : 'Nessun dispositivo connesso',

          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),

        const SizedBox(height: 36,),

        Container(
          width: 200,
          height: 200,

          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: colors.surface,

            border: Border.all(
              color: colors.primary,
              width: 5,
            )
          ),

          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,

            children: [

              if(viewModel.isClientConnected)

              deviceIcon,

              Text(
                viewModel.isClientConnected ? 'Magic Leap 2': "In attesa del dispositivo",
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              )
            ],
          ),
        )
      
      ],
    );
  }

  Widget serverStatusIndicator(bool isServerRunning) {

    final statusColor = isServerRunning ? Colors.green : Colors.grey;

    final statusText = isServerRunning ? 'SERVER ATTIVO' : 'SERVER NON ATTIVO';

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,

      children: [

        Container(
          width: 12,
          height: 12,

          decoration: BoxDecoration(
            color: statusColor,
            shape: BoxShape.circle
          ) ,
        ),

        const SizedBox(width:  8,),

        Text(
          statusText,

          style: TextStyle(
            color: statusColor,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        )
      ],
    );

  }

  Widget serverAddressCard(
    BuildContext context,
    String? ipAddress,
    int port,
    bool isServerRunning
    ) {

    final colors = Theme.of(context).colorScheme;
    final resolvedIpAddress = ipAddress ?? 'Indirizzo IP non disponibile';

    return Card(
      elevation: 8,
      color: isServerRunning ? colors.surface :colors.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),

      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'INDIRIZZO WEBSOCKET',

              style: TextStyle(
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 8,),

            Text(
              'ws://$resolvedIpAddress:$port/ws',

              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 16,
              ),
            ),

            const SizedBox(height: 10,),

            Text(
              isServerRunning ? 'Disponibile': 'Non Disponibile',

              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isServerRunning ? colors.primary : colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        ),
    );
  }

  


}