# Protocollo EcoEye — v2.0

Comunicazione tra il client Unity (Magic Leap 2) e il server Flutter (iPhone), con trascrizione progressiva tramite Whisper.

## Trasporto

- WebSocket non cifrato.
- Indirizzo: `ws://<IP-iPhone>:8080/ws`.
- Una sola connessione client accettata dal server.
- In questo documento “messaggio binario” indica un messaggio WebSocket completo consegnato all’applicazione, non un pacchetto di rete.

## Messaggi testuali

Messaggi contenenti un JSON con due campi stringa:

```json
{ "type": "<tipo>", "content": "<contenuto>" }
```

## Tipi di messaggio

| type                  | Direzione       | content                                  | Significato                                              |
| --------------------- | --------------- | ---------------------------------------- | -------------------------------------------------------- |
| `ping`                | client → server | testo libero                             | Verifica che il server risponda.                         |
| `pong`                | server → client | stesso testo del ping                    | Risposta al ping.                                        |
| `audio_start`         | client → server | `pcm_f32le;sample_rate=48000;channels=1` | Richiede l’apertura di una sessione audio.               |
| `audio_end`           | client → server | stringa vuota                            | Segnala che non arriverà altro audio per la sessione.    |
| `transcription`       | server → client | testo corrente per il pannello          | Aggiornamento della trascrizione, ancora modificabile.   |
| `transcription_final` | server → client | testo completo definitivo     | Conclude con successo la sessione.             |
| `ack`                 | server → client | `audio_start` oppure `audio_end`         | Conferma l’accettazione del comando.                     |
| `error`               | server → client | descrizione dell’errore                  | Segnala un comando rifiutato o un errore della sessione. |

## Formato audio

I messaggi binari contengono esclusivamente campioni audio:

- PCM float 32 bit, little-endian.
- Frequenza di campionamento: 48.000 Hz.
- Un solo canale, mono.
- Nessuna intestazione WAV.
- Un secondo di audio corrisponde a 192.000 byte.
- Ogni messaggio contiene un numero positivo di byte multiplo di quattro.
- La dimensione dei messaggi può variare: non corrisponde necessariamente a una parola, una frase o una finestra di trascrizione.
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

## Apertura e chiusura

1. Il client invia `audio_start` e attende il relativo `ack` prima di inviare audio.
2. Il server conferma l’apertura soltanto quando è pronto a ricevere audio per la trascrizione.
3. Il client invia i messaggi binari nell’ordine temporale dei campioni.
4. Con `audio_end`, il client termina l’invio dell’audio.
5. L’ack di `audio_end` conferma il comando, non il completamento della trascrizione.
6. Il server completa l’elaborazione e invia esattamente un `transcription_final`, anche se il testo risultante è vuoto.
7. Il client può iniziare una nuova sessione soltanto dopo il risultato finale o la conclusione della sessione per errore.

## Gestione delle trascrizioni sul client

Ogni `transcription` contiene il testo corrente prodotto dal riconoscitore in streaming e destinato al pannello.

Il client deve sostituire il testo precedente, senza concatenare gli aggiornamenti.

Esempio:

```text
Primo aggiornamento:    "Vedo una"
Secondo aggiornamento:  "Vedo un albero"
Risultato finale:       "Vedo un albero davanti a me."
```

Anche `transcription_final` sostituisce il testo corrente.

All’apertura di una nuova sessione il client azzera il testo corrente, oppure archivia separatamente il risultato precedente.

## Elaborazione sul server

Il server decodifica i campioni PCM a 32 bit in virgola mobile e li inserisce nel flusso di trascrizione. A `audio_end` conclude lo streaming, ricampiona a 16 kHz tutti i campioni conservati per la sessione e li elabora in un unico passaggio Whisper. Il testo di quest’ultimo passaggio viene inviato con `transcription_final`.

Le finestre di elaborazione sono gestite dal motore di streaming. Non esiste una corrispondenza uno-a-uno fra messaggi audio ricevuti e aggiornamenti testuali.

La frequenza degli aggiornamenti non costituisce una garanzia di tempo di risposta.

## Limiti della prima implementazione

- Una sola sessione attiva o in completamento.
- Durata massima della sessione: 30 secondi di audio, pari a 5.760.000 byte.
- Il limite riguarda l’audio ricevuto, non il tempo trascorso dall’apertura della sessione.
- Il client invia `audio_end` entro questo limite.
- Il superamento del limite interrompe la sessione con un errore.

## Errori

| content                            | Comportamento                                                                                          |
| ---------------------------------- | ------------------------------------------------------------------------------------------------------ |
| `Messaggio JSON non valido`        | Il messaggio viene rifiutato; lo stato della sessione non cambia.                                      |
| `tipo di messaggio non supportato` | Il messaggio viene rifiutato; lo stato non cambia.                                                     |
| `formato audio non valido`         | La richiesta di apertura viene rifiutata.                                                              |
| `sessione già attiva`              | Il nuovo `audio_start` viene rifiutato; la sessione corrente continua.                                 |
| `sessione in completamento`        | Il nuovo `audio_start` viene rifiutato; il client deve attendere l’esito della sessione corrente.      |
| `nessuna sessione audio aperta`    | Audio binario o `audio_end` vengono rifiutati perché la ricezione non è attiva.                        |
| `chunk PCM non valido`             | La sessione viene interrotta se il messaggio binario è vuoto o contiene un numero di byte non multiplo di quattro. |
| `limite audio superato`            | La sessione viene interrotta.                                                                          |
| `Whisper non disponibile`          | La richiesta di apertura viene rifiutata.                                                              |
| `errore di trascrizione`           | La sessione viene interrotta.                                                                          |

Quando una sessione viene interrotta, il server annulla il lavoro corrente e libera le risorse della sessione prima di inviare l’errore. Non invia un risultato finale di successo per quella sessione.

Dopo un errore che interrompe la sessione, il client smette di inviare il relativo audio. Un nuovo tentativo richiede un nuovo `audio_start`.

## Disconnessione

Se la connessione si interrompe, il server annulla la trascrizione corrente e libera le risorse della sessione.

La riconnessione non riprende automaticamente l’audio precedente.

## Storico versioni

- **v2.0** — Trascrizione progressiva, aggiornamenti testuali completi e sostitutivi, risultato finale esplicito.
- **v1.0** — Sessione `audio_start`/`audio_end` con segmentazione lato server descritta ogni 5 secondi.
