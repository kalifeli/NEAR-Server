import 'package:ecoeye_server/server/features/ecoeye_server_view_model.dart';
import 'package:ecoeye_server/tool/whisper_audio_test.dart';
import 'package:flutter/material.dart';

class ScreenServer extends StatefulWidget{

  const ScreenServer({super.key});

  @override
  State<StatefulWidget> createState() {
    return _ScreenServerState();
  }

}

class _ScreenServerState extends State<ScreenServer> with WidgetsBindingObserver{

  final EcoeyeServerViewModel viewModel = EcoeyeServerViewModel();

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

  Future<void> _runWhisperTest() async {
  if (_isTestingWhisper) {
    return;
  }

  setState(() {
    _isTestingWhisper = true;
    _whisperStatus = 'Avvio della prova…';
    _whisperText = '';
  });

  try {
    final text = await runWhisperAudioTest(
      onStatus: (status) {
        debugPrint('[Whisper test] $status');

        if (!mounted) {
          return;
        }

        setState(() {
           _whisperStatus = status;
        });
      },
      onText: (text) {
        if (!mounted) {
          return;
        }

        setState(() {
          _whisperText = text;
        });
      },
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _whisperStatus = 'Prova completata';
      _whisperText = text.trim().isEmpty
          ? 'Nessun testo riconosciuto.'
          : text;
    });
  } catch (error, stackTrace) {

    debugPrint('[Whisper test] Errore: $error');
    debugPrintStack(stackTrace: stackTrace);

    if (!mounted) {
      return;
    }

    setState(() {
      _whisperStatus = 'Errore: $error';
    });
  } finally {
    if (mounted) {
      setState(() {
        _isTestingWhisper = false;
        });
      }
    }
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
                      'EcoEye',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.bold,
                        color: colors.onPrimaryContainer,
                      ),
                    ),

                    const SizedBox(height: 36),

                    cardDispositivoCollegato(context, isServerRunning),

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

                    const SizedBox(height: 16),

                    FilledButton(
                      onPressed: viewModel.isWorking 
                      ? null
                      :() {
                        viewModel.sendTestTranscription();
                      }, 
                      child: Text(
                       "Invia trascrizione",

                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),

                      )
                    ),

                    const SizedBox(height: 24),

                    FilledButton(
                      onPressed: _isTestingWhisper ? null : _runWhisperTest,
                      child: Text(
                        _isTestingWhisper
                            ? 'PROVA WHISPER IN CORSO…'
                            : 'PROVA WHISPER CON WAV',
                      ),
                    ),

                    const SizedBox(height: 12),

                    Text(_whisperStatus),

                    const SizedBox(height: 12),

                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: SelectionArea(
                        child: Text(
                          _whisperText.isEmpty
                              ? 'La trascrizione apparirà qui.'
                              : _whisperText,
                          softWrap: true,
                          maxLines: null,
                          overflow: TextOverflow.visible,
                          style: const TextStyle(
                            fontSize: 18,
                            height: 1.5,
                          ),
                        ),
                      ),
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
  ) {
    final colors = Theme.of(context).colorScheme;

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
              Icon(
                Icons.view_in_ar,
                size: 80,
                color: colors.primary,
              ),

              Text(
                'Magic Leap 2',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600
                ),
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