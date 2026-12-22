# Modalità Gioco AI: istruzioni per chi ci lavora

Programma per Windows in PowerShell 5.1, senza installazioni e senza permessi di amministratore. Tocca programmi veri mentre qualcuno gioca: prima di tutto non deve fare danni e deve saper rimettere tutto a posto.

## Prima di iniziare
- Spiega modifiche e risultati in italiano semplice.
- Leggi `README.md`, poi `git status` e gli ultimi commit.

## File
- `modalita-gioco.ps1`: avvio, icona vicino all'orologio, ciclo principale.
- `motore.ps1`: tutte le funzioni. Non fa niente da solo, così le prove possono caricarlo.
- `rapporto.ps1`: confronto tra partite e pagina HTML.
- `config.esempio.json`: configurazione di partenza. I valori di base stanno in `Config-Base` (`motore.ps1`).
- `installa.ps1`, `disinstalla.ps1` e i due `.bat`: avvio automatico.
- `prove.ps1`: prove automatiche.

## Regole da non rompere
- **Il processo del gioco non si apre e non si modifica mai** (niente priorità, affinità, memoria, handle). ID, nome, percorso e tempi si leggono da WMI. Serve a non dare fastidio agli anti-cheat.
- **Prima si scrive su disco, poi si interviene.** Ogni contenitore fermato e ogni priorità cambiata va in `in-gioco.flag` prima della modifica: se il PC si spegne, al riavvio si ripristina.
- Un errore in un passaggio non deve bloccare gli altri né chiudere il programma.
- Non si chiude mai un programma riconoscendolo solo dalla porta che usa: serve anche il percorso.
- In modo `osserva` non si tocca niente.
- Il consumo di processore si somma per programma, non per processo: col processore pieno ogni singolo processo ne ottiene poco.
- Niente «trucchi» senza una misura che li giustifichi (pulizia della standby list, timer, core riservati, priorità alta al gioco).
- Nessun dato personale nella repository: nomi, percorsi del PC, configurazioni vere.

## Regole tecniche
- File `.ps1` in **UTF-8 con BOM e fine riga CRLF**, compatibili con **Windows PowerShell 5.1**.
- Dopo ogni modifica esegui tutte le prove (meno di un minuto). Usano solo una cartella temporanea:
  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File prove.ps1
  ```
