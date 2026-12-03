# Valutazione delle trascrizioni NEAR

Il computer sostituisce il client del visore e invia registrazioni al server già
presente sullo smartphone. Per ogni registrazione conserva la trascrizione finale,
gli aggiornamenti ricevuti e il confronto con il riferimento. Non usa servizi cloud.
Questa prova misura il percorso dal file audio al server; non misura i microfoni,
la posizione dell'interlocutore o la leggibilità dell'interfaccia del visore.

## 1. Copiare le registrazioni

Mettere i quindici file in `evaluation/audio`, chiamandoli da `R01` a `R15`.
Esempi: `R01.m4a`, `R02.wav`, `R03.m4a`. Non cambiare soltanto l'estensione:
il programma riconosce e converte il formato reale del file.
Sono supportati WAV, M4A, MP3, FLAC, AAC, AIFF, CAF, OGG e audio in MP4/MOV,
se leggibili da FFmpeg. Sono accettati uno o due canali e fino a 120 secondi.
Se esistono due file con lo stesso identificativo e formato diverso, specificare
il percorso completo con estensione in `manifest.json`.

## 2. Verificare il testo effettivamente pronunciato

I quindici file in `evaluation/references` contengono le tracce proposte nella chat.
Ascoltare ogni audio e correggere il corrispondente TXT se sono state pronunciate
parole differenti, ripetizioni o esitazioni. Non confrontare una lettura diversa
con il copione iniziale: si conterebbero anche differenze non dovute al riconoscitore.
Non pronunciare i titoli o gli identificativi R01, R02: i riferimenti non li includono.

Nel manifest indicare la voce e la condizione reale della prova. `voce_1` e
`originale` sono valori iniziali modificabili, non informazioni ricavate dall'audio.
Non assegnare distanze del Magic Leap 2 a registrazioni effettuate con altri microfoni.

## 3. Controllare i file senza contattare il server

Aprire il Terminale ed eseguire:

```sh
cd /Users/alessandrofeliziani/development/ecoeye_server
./evaluation/near check --only R01
```

Il comando verifica audio e riferimento e mostra durata e numero di parole.
Per controllare tutti i file:

```sh
./evaluation/near check
```

FFmpeg e FFprobe sono già disponibili sul computer esaminato. Il comando usa
l'SDK Dart già installato con Flutter; non richiede nuovi pacchetti Dart o Python.
In caso di errore sui livelli audio, nessuna normalizzazione del volume viene
applicata automaticamente: i campioni devono rientrare in [-1,1], come richiede
il decoder del server. Per percorsi personalizzati sono disponibili
`--ffmpeg PERCORSO`, `--ffprobe PERCORSO` e la variabile `NEAR_DART`.

## 4. Preparare lo smartphone

- Collegare computer e smartphone alla stessa rete locale, oppure collegare
  il computer all'hotspot dello smartphone.
- Aprire l'applicazione NEAR, avviare il server e attendere che risulti attivo.
- Annotare l'indirizzo WebSocket effettivamente mostrato nell'applicazione.
- Lasciare l'applicazione in primo piano e lo schermo acceso durante la prova.
- Scollegare il Magic Leap 2: il server accetta un solo client alla volta.
- Usare la build con il modello e i parametri che si intendono valutare.

Il computer non carica Whisper: il riconoscimento resta sullo smartphone.
Se i modelli sono già disponibili sul dispositivo, il test richiede solo la rete locale.

## 5. Provare una sola registrazione

Nel comando seguente sostituire l'indirizzo con quello mostrato dallo smartphone
e il nome del dispositivo con quello realmente usato:

```sh
./evaluation/near run --server ws://192.168.1.254:8080/ws --device "iphone 17" --only R01
```

Con la versione del server che esegue un passaggio Whisper sull'intera sessione
dopo `audio_end`, il WER misura il risultato di quel passaggio. Gli aggiornamenti
dei sottotitoli durante lo streaming restano nei log per un'analisi separata.
Usare registrazioni entro il limite di 30 secondi di audio per sessione.

Il programma attende l'ACK di audio_start, invia blocchi da 100 ms alla loro
cadenza temporale e, dopo audio_end, attende transcription_final. Due ACK non
sono considerati una prova completata. La connessione viene chiusa prima di
passare alla registrazione successiva.

Il formato trasmesso è mono a 48 kHz, float32 little-endian. Se la sorgente
è stereo, i canali sono mediati con (L+R)/2. Le altre frequenze sono ricampionate
da FFmpeg a 48 kHz prima dell'invio. Non sono applicati filtri di riduzione del
rumore o normalizzazione del volume. Questa preparazione va descritta nel metodo.

## 6. Eseguire tutte le registrazioni

Quando la prova R01 ha ricevuto la trascrizione finale:

```sh
./evaluation/near run --server ws://192.168.1.44:8080/ws --device "nome e modello smartphone"
```

Ogni esecuzione crea una cartella nuova in `evaluation/runs`. Il percorso viene
stampato nel Terminale. È anche possibile specificare `--out evaluation/runs/prova_01`:
il programma rifiuta una cartella esistente per preservare le prove precedenti.
I limiti iniziali sono 10 s per la connessione, 15 s per l'ACK iniziale e 180 s
per il risultato finale dopo audio_end. Per un'attesa finale maggiore usare
`--final-timeout 300`, mantenendo e documentando lo stesso limite nel confronto.
Se il server non è raggiungibile, il resto della serie rimane non eseguito.

## 7. Leggere i risultati

Nella cartella dell'esecuzione:

- `risultati.csv`: una riga per audio con esito, S, D, I e WER; separatore punto
  e virgola, decimali con virgola per l'apertura nei fogli di calcolo italiani.
- `summary.json` e `RIEPILOGO.txt`: conteggi e WER complessivo sulle prove completate.
- `transcripts/R01.txt`: trascrizione finale non corretta manualmente.
- `events/R01.jsonl`: messaggi inviati/ricevuti e tempi rilevati dal computer.
- `trials/R01.json`: dati dell'audio, riferimento, trascrizione, conteggi e
  allineamento parola per parola delle sostituzioni, omissioni e inserimenti.
- `references`: copia dei riferimenti effettivamente usati per l'esecuzione.
- `metadata.json`: dispositivo dichiarato, indirizzo, conversione, intervalli e timeout.
- `whisper_transcriber_local_snapshot.dart.txt`: copia della configurazione locale,
  quando disponibile. Non verifica quale build sia installata sullo smartphone.

`completed` significa che è arrivata la trascrizione finale. Un risultato finale
vuoto ha WER 100% se il riferimento contiene parole. Un timeout o un errore
tecnico resta senza WER e viene contato fra le prove fallite/non eseguite.
Se tutte le prove falliscono, il WER complessivo è non calcolabile, non zero.
I resoconti vengono aggiornati dopo ogni registrazione; verificare sempre che
il numero delle prove completate coincida con quello atteso.

Il tempo `final_wait_seconds` misura l'attesa dopo audio_end, dal computer.
Non è la latenza del parlato visualizzato nel visore. Le trascrizioni intermedie
sono conservate nei log ma non concatenate per il punteggio: si usa il testo finale.

## Regole di calcolo

WER = (S + D + I) / numero di parole del riferimento × 100.
Il programma esegue un allineamento a distanza di modifica minima sulle parole,
con costo unitario e preferenza deterministica sostituzione/omissione/inserimento
nei pareggi. Il WER complessivo usa la somma degli errori divisa per la somma
delle parole di riferimento, non la media delle percentuali per frase.
Può superare 100% in presenza di molte inserzioni.

Normalizzazione `it-words-v1`, uguale per riferimento e output:

- minuscole;
- punteggiatura, apostrofi e trattini trattati come separatori;
- accenti conservati, con composizione delle comuni vocali accentate italiane;
- spazi multipli ridotti;
- numeri non convertiti in lettere e viceversa;
- esitazioni e ripetizioni non eliminate.

Per esempio, `L'amico` e `l’amico` diventano entrambi `l amico`;
`quindici` e `15` rimangono differenti. Queste regole definiscono il punteggio
e vanno dichiarate nella tesi. Il WER non misura direttamente comprensione,
leggibilità o qualità dell'interfaccia AR.

## Correggere un riferimento senza inviare di nuovo l'audio

Dopo aver verificato una discrepanza nel riferimento, correggere il TXT originale
e usare il percorso della precedente esecuzione:

```sh
./evaluation/near score --run evaluation/runs/NOME_CARTELLA
```

Il ricalcolo crea una sottocartella nuova e conserva i risultati originali.
Per ripetere una prova limitata a R01, aggiungere `--only R01` anche al ricalcolo.
Non correggere il testo prodotto automaticamente dal riconoscitore.

## Fonti metodologiche

- Hugging Face, Evaluation metrics for ASR:
  https://huggingface.co/learn/audio-course/chapter5/evaluation
- Dart, WebSocket:
  https://api.dart.dev/dart-io/WebSocket-class.html

BibTeX essenziale:

```bibtex
@misc{huggingface_asr_evaluation,
  author = {{Hugging Face}},
  title = {Evaluation metrics for ASR},
  url = {https://huggingface.co/learn/audio-course/chapter5/evaluation}
}
@misc{dart_websocket,
  author = {{Dart}},
  title = {WebSocket class},
  url = {https://api.dart.dev/dart-io/WebSocket-class.html}
}
```
