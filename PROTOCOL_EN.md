# NEAR Protocol — v2.1

Communication between the Unity client (Magic Leap 2) and the Flutter server (iPhone), with progressive transcription by Whisper.

## Transport

- Unencrypted WebSocket without authentication: use a private network, for example the smartphone's personal hotspot.
- Address: `ws://<iPhone-IP>:8080/ws`. The server listens on all IPv4 interfaces of the phone; with the hotspot enabled the iPhone usually has the address `172.20.10.1`.
- One client connection at a time.
- HTTP responses to rejected requests:
  - `404 Not Found`: path other than `/ws`;
  - `400 Bad Request`: request that is not a WebSocket upgrade;
  - `503 Service Unavailable`: a client is already connected or connecting.
- In this document, “binary message” means a complete WebSocket message delivered to the application, not a network packet.

## Text messages

Messages containing a JSON object with two string fields:

```json
{ "type": "<type>", "content": "<content>" }
```

Both fields are required and must be strings. Any additional fields are ignored.

## Message types

| type                  | Direction       | content                                    | Meaning                                                          |
| --------------------- | --------------- | ------------------------------------------ | ---------------------------------------------------------------- |
| `ping`                | client → server | free text                                  | Checks that the server responds.                                 |
| `pong`                | server → client | same text as the ping                      | Reply to the ping.                                               |
| `audio_start`         | client → server | `pcm_f32le;sample_rate=48000;channels=1`   | Requests the opening of an audio session.                        |
| `audio_end`           | client → server | empty string                               | Signals that no more audio will arrive for the session.          |
| `transcription`       | server → client | confirmed text + provisional text          | Transcription update; the final part may still change.          |
| `transcription_final` | server → client | confirmed text of the whole session        | Successfully concludes the session; may be empty.               |
| `ack`                 | server → client | `audio_start` or `audio_end`               | Confirms that the command was accepted.                          |
| `error`               | server → client | error description                          | Reports a rejected command or a session error.                   |

The content of `audio_start` must match the string above character by character.

## Audio format

Binary messages contain audio samples only:

- 32-bit float PCM, little-endian.
- Sample rate: 48,000 Hz.
- One channel, mono. The client obtains mono by averaging the two stereo channels captured by Magic Leap 2.
- No WAV header.
- One second of audio corresponds to 192,000 bytes.
- Each message contains a positive number of bytes that is a multiple of four.
- Each sample must be a finite number between −1 and 1.
- Message size may vary: the client sends one message for each block delivered by the headset microphone, which does not correspond to a word, a sentence or a transcription window.
- Format and sample rate stay the same for the whole session.

## Session sequence

```text
client                                      server
  │── audio_start ───────────────────────────►│
  │◄──────────────────── ack: audio_start ────│
  │── [binary audio] ────────────────────────►│
  │── [binary audio] ────────────────────────►│
  │◄──────────────────── transcription ───────│
  │── [binary audio] ────────────────────────►│
  │◄──────────────────── transcription ───────│
  │── audio_end ─────────────────────────────►│
  │◄──────────────────── ack: audio_end ──────│
  │                                           │ processes the remaining audio
  │◄──────────────────── transcription_final  │
```

A `transcription` already being processed may also arrive after `ack: audio_end` and before `transcription_final`.

## Opening and closing

1. The client sends `audio_start` and turns on the microphone only after receiving the corresponding `ack`.
2. The server opens the transcription session and sends the `ack` immediately. The Whisper and Silero VAD models are loaded when the server starts, before it accepts connections.
3. The client sends binary messages one at a time, in the temporal order of the samples.
4. When the stop button is pressed, the client stops the microphone, waits until the last audio block has been sent, and then sends `audio_end`.
5. The `audio_end` ack confirms the command, not the completion of the transcription.
6. The server completes processing and sends exactly one `transcription_final`, even if the resulting text is empty, provided the connection is still open.
7. The server handles messages in order of arrival and does not read new messages while completing the session: messages sent in the meantime are handled after `transcription_final`.
8. The client re-enables the start button, and therefore a new session, only when it receives `transcription_final`.

## Handling transcriptions on the client

Each `transcription` contains the current text of the whole session: the part already confirmed followed by the provisional part.

The client must replace the previous text, without concatenating updates.

Example:

```text
First update:    "Vedo una"
Second update:   "Vedo un albero"
Final result:    "Vedo un albero davanti a me."
```

`transcription_final` also replaces the current text.

When a new session opens, the client clears the displayed text.

Splitting the text into pages and the time each page stays on screen are handled by the client and are not part of the protocol.

## Processing on the server

The server decodes the 32-bit floating-point PCM samples and feeds them into the transcription stream of the `whisper_cpp_flutter_plus` library (Whisper `base` model, Italian language, Silero VAD enabled).

- The library resamples the audio from 48 kHz to 16 kHz as it arrives.
- After at least 1 second of new audio it starts a Whisper pass on a window of at most 12 seconds.
- A segment is confirmed when it stays the same in two consecutive passes and ends at least 3 seconds before the end of the received audio. If the window is full, the oldest segments are confirmed anyway.
- Audio that has been confirmed is discarded from memory; the confirmed text is passed to Whisper as context for the following passes.
- If a pass is still running when new audio arrives, the next one starts when it ends: on a slow device the delay can therefore grow.

On `audio_end` the server closes the audio input, waits for the running pass and processes the audio not yet confirmed. All remaining segments are confirmed, and `transcription_final` contains the confirmed text of the whole session.

There is no one-to-one correspondence between received audio messages and text updates.

The update rate is not a guarantee of response time.

## Errors

| content                                                   | Cause and behavior                                                                                                             |
| --------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ |
| `Messaggio JSON non valido`                               | Malformed JSON, missing or non-string fields, or unknown `type`. The message is rejected; the state does not change.          |
| `ERRORE: tipo di messaggio non supportato`                | Known type that the client must not send (`pong`, `transcription`, `transcription_final`, `ack`, `error`). The state does not change. |
| `ERRORE: formato audio non valido`                        | The content of `audio_start` does not match the expected format. The opening request is rejected.                             |
| `ERRORE: segmento già aperto`                             | `audio_start` during an active session. It is rejected; the current session continues.                                        |
| `Impossibile avviare la trascrizione mediante Whisper : <detail>` | The transcription session cannot be created. The opening request is rejected and no `ack` is sent.                     |
| `ERRORE: nessun segmento aperto`                          | `audio_end` without an active session. It is rejected.                                                                         |
| `ERRORE:  segmento non iniziato`                          | Binary audio without an active session. The message is discarded. (In the code the text contains two spaces after the colon.) |
| `Chunk PCM non valido`                                    | Empty binary message, or a byte count that is not a multiple of four. The session is interrupted.                             |
| `Campione PCM non valido`                                 | Sample that is not finite or lies outside the range [−1, 1]. The session is interrupted.                                       |
| `Errore durante la trascrizione <detail>`                 | Recognizer error during the session or its completion. The session is interrupted.                                            |

Error texts are reported exactly as the server sends them, in Italian.

When a session is interrupted, the server sends no final result for that session and considers it closed: subsequent audio receives `ERRORE:  segmento non iniziato`, and an `audio_end` receives `ERRORE: nessun segmento aperto`. A new attempt requires a new `audio_start`.

The server cancels the transcription and frees its resources immediately for PCM sample errors; for recognizer errors it does so when the next message arrives.

In the current version the client writes received errors to the log, but does not stop the microphone or reset the button. After an error that interrupts the session, the headset application must be restarted.

## Disconnection

If the connection drops, the server cancels the current transcription, frees the session resources and accepts a new connection again.

At startup the client tries to connect up to 10 times, with a maximum of 5 seconds per attempt and a 2-second pause between attempts. If the connection drops during use, the client shows “Connessione persa.” and does not reconnect automatically.

Reconnecting does not resume the audio of the previous session.
