# Protocollo EcoEye — v1.0

Comunicazione tra il client Unity (Magic Leap 2) e il server Flutter (iPhone).

## Trasporto
- WebSocket, non cifrato
- Indirizzo: `ws://<IP-iPhone>:8080/ws`
- Con l'hotspot personale dell'iPhone l'IP è `172.20.10.1`

## Messaggi testuali
Frame di testo contenenti un JSON con due campi stringa:

```json
{ "type": "<tipo>", "content": "<contenuto>" }
```

## Tipi di messaggio

| type            | Direzione       | content                                  | Significato                     |
|-----------------|-----------------|------------------------------------------|---------------------------------|
| `ping`          | client → server | testo libero                             | verifica che il server risponda |
| `pong`          | server → client | stesso testo del ping                    | risposta al ping                |
| `audio_start`   | client → server | `pcm_s16le;sample_rate=16000;channels=1` | apre una sessione di ascolto    |
| `audio_end`     | client → server | `""`                                     | chiude la sessione di ascolto   |
| `transcription` | server → client | testo trascritto                         | sottotitolo di un segmento      |
| `ack`           | server → client | `audio_start` oppure `audio_end`         | conferma ricezione del comando  |
| `error`         | server → client | descrizione dell'errore                  | vedi sezione Errori             |

## Formato audio (frame binari)
- PCM signed 16 bit, little-endian
- 16.000 Hz, mono
- 1 secondo = 32.000 byte
- Dimensione dei frame libera: il server non fa assunzioni sui chunk

## Sequenza di una sessione

```
client                                server
  │── audio_start (formato) ────────────►│
  │◄──────────────────────── ack ────────│
  │── [binario] ───────────────────────►│
  │── [binario] ───────────────────────►│  ogni 5 s di audio (160.000 byte):
  │◄────────────── transcription ────────│  il server trascrive un segmento
  │── [binario] ───────────────────────►│
  │── audio_end ───────────────────────►│
  │◄────────────── transcription ────────│  ultimo pezzo rimasto
  │◄──────────────────────── ack ────────│
```

## Regole
1. I frame binari sono accettati **solo** tra `audio_start` e `audio_end`.
2. Una sola sessione alla volta per connessione.
3. Il server divide l'audio in segmenti da **5 secondi** (160.000 byte),
   in base ai byte ricevuti e non al numero di frame.
4. Le trascrizioni arrivano **nello stesso ordine** dei segmenti.

## Errori

| content                       | Causa                                       |
|-------------------------------|---------------------------------------------|
| `Messaggio JSON non valido`   | il frame di testo non è un JSON valido      |
| `formato audio non valido`    | content di `audio_start` diverso dal formato|
| `segmento non iniziato`       | frame binario senza `audio_start` prima     |
| `tipo di messaggio non supportato` | `type` sconosciuto                     |

## Storico versioni
- **v1.0** — sessione unica `audio_start`/`audio_end`, segmentazione lato server.
