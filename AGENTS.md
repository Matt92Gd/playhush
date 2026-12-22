# Modalità Gioco: istruzioni per chi ci lavora

Programma per Windows: un solo `.exe` in C# (finestra WPF) che contiene il motore in PowerShell 5.1, senza installazioni e senza permessi di amministratore. Tocca programmi veri mentre qualcuno gioca: prima di tutto non deve fare danni e deve saper rimettere tutto a posto.

## Prima di iniziare
- Spiega modifiche e risultati in italiano semplice.
- Leggi `README.md`, poi `git status` e gli ultimi commit.

## File
- `motore.ps1`: tutte le funzioni, versione e valori di base (`Config-Base`). Non fa niente da solo, così le prove possono caricarlo.
- `ciclo.ps1`: ciclo principale, dati per la finestra e ordini che arrivano da lei.
- `src/Programma.cs`: avvio, copia unica, motore in un thread separato. `Ponte` è l'unico contatto tra motore e finestra.
- `src/Finestra.xaml`, `src/Finestra.cs`: aspetto e comportamento. `src/Sensori.cs`: letture leggere. `src/Nvidia.cs`: impostazioni del driver, in lettura. `src/Icona.cs`: icona disegnata dal codice. `src/Esempio.cs`: dati inventati.
- `compila.ps1`: crea `ModalitaGioco.exe` (non va nella repository, si allega alla release).
- `prove.ps1`: prove automatiche. `config.esempio.json`: configurazione di partenza.

## Regole da non rompere
- **Il processo del gioco non si apre e non si modifica mai** (niente priorità, affinità, memoria, handle). ID, nome, percorso e tempi si leggono da WMI. Serve a non dare fastidio agli anti-cheat. Unica eccezione, in `Entra-In-Gioco`: ridargli priorità e core se era stato frenato prima di essere riconosciuto.
- **Prima si scrive su disco, poi si interviene.** Ogni contenitore fermato, priorità cambiata, limite di core, programma chiuso e piano energetico va in `in-gioco.flag` prima della modifica: se il PC si spegne, al riavvio si ripristina.
- Un errore in un passaggio non deve bloccare gli altri né chiudere il programma.
- Non si chiude mai un programma riconoscendolo solo dalla porta che usa: serve anche il percorso.
- In modo `osserva` non si tocca niente.
- I programmi si chiudono solo con le buone (come con la X), mai a forza: potrebbero avere un lavoro da salvare.
- I launcher restano protetti: un gioco avviato da un programma rallentato erediterebbe la sua priorità.
- Con MSI Afterburner si legge e si confronta. Mai scrivere tensioni o frequenze.
- Controllo PC e consigli NVIDIA sono di sola lettura: `src/Nvidia.cs` non deve mai avere funzioni che scrivono nel driver.
- Il limite di core vale solo per chi disturba, passa ai programmi figli e si toglie da tutta la famiglia. Chi è frenato si giudica dal suo consumo, non dal processore totale: altrimenti si accende e si spegne di continuo.
- Nel README si promette solo ciò che è stato misurato. La priorità da sola non aumenta gli FPS.
- I comandi esterni passano da `Comando`: nessuna finestra nera deve comparire sopra il gioco. A finestra nascosta non si leggono i sensori.
- Il consumo di processore si somma per programma, non per processo: col processore pieno ogni singolo processo ne ottiene poco.
- Niente «trucchi» senza una misura che li giustifichi (pulizia della standby list, timer, core assegnati al gioco, priorità alta al gioco).
- Nessun dato personale nella repository: nomi, percorsi del PC, configurazioni vere.

## Regole tecniche
- File `.ps1` in **UTF-8 con BOM e fine riga CRLF**, compatibili con **Windows PowerShell 5.1**. C# fino alla **versione 5**: è quella del compilatore incluso in Windows.
- Immagini del README: `ModalitaGioco.exe --foto cartella` (aggiungi `--chiaro` per il tema chiaro). Usano solo dati inventati.
- Dopo ogni modifica esegui tutte le prove (meno di un minuto: le tre parti girano insieme, `-Parte funzioni|programma|giro` ne esegue una sola). Usano solo una cartella temporanea:
  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File prove.ps1
  ```
