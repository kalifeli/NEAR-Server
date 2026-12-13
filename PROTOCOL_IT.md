# Protocollo NEAR — v2.1

Comunicazione tra il client Unity (Magic Leap 2) e il server Flutter (iPhone), con trascrizione progressiva tramite Whisper.

## Trasporto

- WebSocket non cifrato e senza autenticazione: usare una rete privata, per esempio l'hotspot personale dello smartphone.
- Indirizzo: `ws://<IP-iPhone>:8080/ws`. Il server ascolta su tutte le interfacce IPv4 del telefono; con l'hotspot attivo l'iPhone ha di norma l'indirizzo `172.20.10.1`.
- Una sola connessione client alla volta.
- Risposte HTTP alle richieste rifiutate:
  - `404 Not Found`: percorso diverso da `/ws`;
  - `400 Bad Request`: richiesta che non è un upgrade WebSocket;
  - `503 Service Unavailable`: un client è già connesso o in connessione.
- In questo documento “messaggio binario” indica un messaggio WebSocket completo consegnato all’applicazione, non un pacchetto di rete.

## Messaggi testuali

Messaggi contenenti un JSON con due campi stringa:

```json
{ "type": "<tipo>", "content": "<contenuto>" }
```

Entrambi i campi sono obbligatori e devono essere stringhe. Eventuali campi aggiuntivi vengono ignorati.

## Tipi di messaggio

| type                  | Direzione       | content                                    | Significato                                                     |
| --------------------- | --------------- | ------------------------------------------ | --------------------------------------------------------------- |
| `ping`                | client → server | testo libero                               | Verifica che il server risponda.                                |
| `pong`                | server → client | stesso testo del ping                      | Risposta al ping.                                               |
| `audio_start`         | client → server | `pcm_f32le;sample_rate=48000;channels=1`   | Richiede l’apertura di una sessione audio.                      |
| `audio_end`           | client → server | stringa vuota                              | Segnala che non arriverà altro audio per la sessione.           |
| `transcription`       | server → client | testo confermato + testo provvisorio       | Aggiornamento della trascrizione; la parte finale può cambiare. |
| `transcription_final` | server → client | testo confermato dell’intera sessione      | Conclude con successo la sessione; può essere vuoto.            |
| `ack`                 | server → client | `audio_start` oppure `audio_end`           | Conferma l’accettazione del comando.                            |
| `error`               | server → client | descrizione dell’errore                    | Segnala un comando rifiutato o un errore della sessione.        |

Il contenuto di `audio_start` deve coincidere carattere per carattere con la stringa indicata.

## Formato audio

I messaggi binari contengono esclusivamente campioni audio:

- PCM float 32 bit, little-endian.
- Frequenza di campionamento: 48.000 Hz.
- Un solo canale, mono. Il client ottiene il mono come media dei due canali stereo acquisiti da Magic Leap 2.
- Nessuna intestazione WAV.
- Un secondo di audio corrisponde a 192.000 byte.
- Ogni messaggio contiene un numero positivo di byte multiplo di quattro.
- Ogni campione deve essere un numero finito compreso tra −1 e 1.
- La dimensione dei messaggi può variare: il client invia un messaggio per ogni blocco consegnato dal microfono del visore, che non corrisponde a una parola, una frase o una finestra di trascrizione.
- Formato e frequenza rimangono invariati per tutta la sessione.

## Sequenza di una sessione

```text
client                                      server
  │── audio_start ───────────────────────────►│
  │◄──────────────────── ack: audio_start ────│
  │── [audio binario] ───────────────────────►│
  │── [audio binario] ───────────────────────►│
  │◄──────────────────── transcription ───────│
  │── [audio binario] ───────────────────────►│
  │◄──────────────────── transcription ───────│
  │── audio_end ─────────────────────────────►│
  │◄──────────────────── ack: audio_end ──────│
  │                                           │ elabora l’audio restante
  │◄──────────────────── transcription_final  │
```

Un `transcription` già in elaborazione può arrivare anche dopo `ack: audio_end` e prima di `transcription_final`.

## Apertura e chiusura

1. Il client invia `audio_start` e attiva il microfono solo dopo aver ricevuto il relativo `ack`.
2. Il server apre la sessione di trascrizione e invia subito l’`ack`. I modelli Whisper e Silero VAD vengono caricati all’avvio del server, prima che accetti connessioni.
3. Il client invia i messaggi binari uno alla volta, nell’ordine temporale dei campioni.
4. Alla pressione del pulsante di arresto, il client ferma il microfono, attende l’invio dell’ultimo blocco audio e poi invia `audio_end`.
5. L’ack di `audio_end` conferma il comando, non il completamento della trascrizione.
6. Il server completa l’elaborazione e invia esattamente un `transcription_final`, anche se il testo risultante è vuoto, purché la connessione sia ancora aperta.
7. Il server elabora i messaggi nell’ordine di arrivo e non legge nuovi messaggi mentre completa la sessione: quelli inviati nel frattempo vengono gestiti dopo `transcription_final`.
8. Il client riabilita il pulsante di avvio, e quindi una nuova sessione, solo alla ricezione di `transcription_final`.

## Gestione delle trascrizioni sul client

Ogni `transcription` contiene il testo corrente dell’intera sessione: la parte già confermata seguita dalla parte provvisoria.

Il client deve sostituire il testo precedente, senza concatenare gli aggiornamenti.

Esempio:

```text
Primo aggiornamento:    "Vedo una"
Secondo aggiornamento:  "Vedo un albero"
Risultato finale:       "Vedo un albero davanti a me."
```

Anche `transcription_final` sostituisce il testo corrente.

All’apertura di una nuova sessione il client azzera il testo mostrato.

La suddivisione del testo in pagine e il tempo di permanenza di ciascuna pagina sono gestiti dal client e non fanno parte del protocollo.

## Elaborazione sul server

Il server decodifica i campioni PCM a 32 bit in virgola mobile e li inserisce nel flusso di trascrizione della libreria `whisper_cpp_flutter_plus` (modello Whisper `base`, lingua italiana, Silero VAD attivo).

- La libreria ricampiona l’audio da 48 kHz a 16 kHz man mano che arriva.
- Dopo almeno 1 secondo di nuovo audio avvia un passaggio Whisper su una finestra di al massimo 12 secondi.
- Un segmento viene confermato quando rimane uguale in due passaggi consecutivi e termina almeno 3 secondi prima della fine dell’audio ricevuto. Se la finestra è piena, i segmenti più vecchi vengono confermati comunque.
- L’audio già confermato viene scartato dalla memoria; il testo confermato viene passato a Whisper come contesto per i passaggi successivi.
- Se un passaggio è ancora in corso quando arriva nuovo audio, il successivo parte al suo termine: con un dispositivo lento il ritardo può quindi crescere.

A `audio_end` il server chiude l’ingresso dell’audio, attende il passaggio in corso ed elabora l’audio non ancora confermato. Tutti i segmenti rimanenti vengono confermati e `transcription_final` contiene il testo confermato dell’intera sessione.

Non esiste una corrispondenza uno-a-uno fra messaggi audio ricevuti e aggiornamenti testuali.

La frequenza degli aggiornamenti non costituisce una garanzia di tempo di risposta.


## Errori

| content                                                   | Causa e comportamento                                                                                                         |
| --------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| `Messaggio JSON non valido`                               | JSON malformato, campi mancanti o non stringa, oppure `type` sconosciuto. Il messaggio viene rifiutato; lo stato non cambia.  |
| `ERRORE: tipo di messaggio non supportato`                | Tipo noto ma che il client non deve inviare (`pong`, `transcription`, `transcription_final`, `ack`, `error`). Lo stato non cambia. |
| `ERRORE: formato audio non valido`                        | Il contenuto di `audio_start` non coincide con il formato atteso. La richiesta di apertura viene rifiutata.                   |
| `ERRORE: segmento già aperto`                             | `audio_start` durante una sessione attiva. Viene rifiutato; la sessione corrente continua.                                    |
| `Impossibile avviare la trascrizione mediante Whisper : <dettaglio>` | La sessione di trascrizione non può essere creata. La richiesta di apertura viene rifiutata e non viene inviato l’`ack`. |
| `ERRORE: nessun segmento aperto`                          | `audio_end` senza una sessione attiva. Viene rifiutato.                                                                       |
| `ERRORE:  segmento non iniziato`                          | Audio binario senza una sessione attiva. Il messaggio viene scartato. (Nel codice il testo contiene due spazi dopo i due punti.) |
| `Chunk PCM non valido`                                    | Messaggio binario vuoto o con un numero di byte non multiplo di quattro. La sessione viene interrotta.                        |
| `Campione PCM non valido`                                 | Campione non finito o fuori dall’intervallo [−1, 1]. La sessione viene interrotta.                                           |
| `Errore durante la trascrizione <dettaglio>`              | Errore del riconoscitore durante la sessione o il completamento. La sessione viene interrotta.                               |

Quando una sessione viene interrotta, il server non invia un risultato finale per quella sessione e la considera chiusa: l’audio successivo riceve `ERRORE:  segmento non iniziato` e un `audio_end` riceve `ERRORE: nessun segmento aperto`. Un nuovo tentativo richiede un nuovo `audio_start`.

Il server annulla la trascrizione e libera le risorse subito per gli errori sui campioni PCM; per gli errori del riconoscitore lo fa alla ricezione del messaggio successivo.

Nella versione attuale il client registra gli errori ricevuti nel log, ma non ferma il microfono e non ripristina il pulsante. Dopo un errore che interrompe la sessione occorre riavviare l’applicazione sul visore.

## Disconnessione

Se la connessione si interrompe, il server annulla la trascrizione corrente, libera le risorse della sessione e torna ad accettare una nuova connessione.

All’avvio il client tenta la connessione fino a 10 volte, con un tempo massimo di 5 secondi per tentativo e una pausa di 2 secondi tra un tentativo e l’altro. Se la connessione cade durante l’uso, il client mostra “Connessione persa.” e non si riconnette automaticamente.

La riconnessione non riprende l’audio della sessione precedente.
