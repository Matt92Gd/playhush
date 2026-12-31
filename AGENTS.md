# PlayHush: istruzioni per chi ci lavora

Programma per Windows: un solo `.exe` in C# (finestra WPF) che contiene il motore in PowerShell 5.1. Si installa da solo per l'utente, oppure si usa senza installarlo, sempre senza permessi di amministratore. Tocca programmi veri mentre qualcuno gioca: prima di tutto non deve fare danni e deve saper rimettere tutto a posto.

## Prima di iniziare
- Spiega modifiche e risultati in italiano semplice.
- Leggi `README.md`, poi `git status` e gli ultimi commit.

## File
- `motore.ps1`: le funzioni del motore, versione e valori di base (`Config-Base`). Non fa niente da solo, così le prove possono caricarlo.
- `controllo.ps1`: Controllo PC, dischi USB, scritture e impostazioni NVIDIA. Si carica dopo `motore.ps1` e, come lui, non fa niente da solo.
- `ciclo.ps1`: ciclo principale, dati per la finestra e ordini che arrivano da lei.
- `src/Programma.cs`: avvio, copia unica, motore in un thread separato. `Ponte` è l'unico contatto tra motore e finestra.
- `src/Finestra.xaml`, `src/Finestra.cs`: aspetto e comportamento. `src/Menu.cs`: colori del menu vicino all'orologio. `src/Sensori.cs`: letture leggere. `src/Processore.cs`: com'è fatto il processore secondo Windows (tipi di core, cache L3). `src/Scheda.cs`: scheda NVIDIA letta dal driver (NVML), per finestra e motore. `src/Vedetta.cs`: mentre si gioca guarda ogni 2 secondi (1 se c'è un sospetto) chi pesa e avvisa il motore. `src/Nvidia.cs`: impostazioni globali del driver. `src/Icona.cs`: icona disegnata dal codice. `src/Registro.cs`: l'unico punto che scrive nel registro. `src/Chiusura.cs`: chiusura con le buone. `src/Esempio.cs`: dati inventati.
- `src/Installazione.cs`: installa, aggiorna e toglie il programma; estrae PresentMon; permesso per gli FPS. `src/Lingua.cs`, `src/Inglese.txt`: traduzione. `terzi/`: PresentMon ufficiale e la sua licenza, che deve sempre viaggiare con lui.
- `compila.ps1`: crea `PlayHush.exe` (non va nella repository).
- `NOVITA.md`: una sezione `## versione` per ogni release. `.github/workflows/release.yml`: caricando il tag `vX.Y.Z` fa prove, exe, attestazione e release con quelle note. Caricare il tag significa pubblicare: solo con l'ok di chi gestisce il progetto.
- `prove.ps1`: prove automatiche. `config.esempio.json`: configurazione di partenza.

## Regole da non rompere
- **Il processo del gioco non si apre e non si modifica mai** (niente priorità, affinità, memoria, handle). ID, nome, percorso e tempi si leggono da WMI o dall'elenco dei processi del kernel (`NtQuerySystemInformation`), mai aprendo il processo. Serve a non dare fastidio agli anti-cheat. Unica eccezione, in `Entra-In-Gioco`: ridargli priorità e core se era stato frenato prima di essere riconosciuto.
- **Il ricordo su disco non si perde.** `Salva-Stato` scrive in `in-gioco.flag.nuovo`, lo fa arrivare sul disco e solo allora lo mette al posto di quello vero (la versione di prima resta in `.prima`). Se non riesce dà errore, e chi chiama si ferma prima di intervenire: senza ricordo non si interviene. Un file rovinato non diventa mai uno stato vuoto: `Leggi-Stato` lo copia in `.illeggibile` e riparte dalla memoria o dalla riserva.
- **Prima si scrive su disco, poi si interviene.** Ogni contenitore fermato, priorità cambiata, limite di core, programma chiuso e piano energetico va in `in-gioco.flag` prima della modifica: se il PC si spegne, al riavvio si ripristina.
- **La vedetta osserva e basta.** Solo il motore decide, scrive in `in-gioco.flag` e interviene: due che scrivono insieme perderebbero il ricordo. Il suo avviso è un sospetto: `Bilancia` rifà il conto con tutte le regole. Se si ferma, resta il giro normale, che è anche l'unico a liberare chi si calma.
- Un errore in un passaggio non deve bloccare gli altri né chiudere il programma.
- **Spegnimento di Windows (`spegnimento`) non è «Esci»:** si salva la partita e basta, in pochi secondi. Niente programmi riaperti, niente Docker: `in-gioco.flag` resta su disco e il ripristino si fa al prossimo avvio.
- **Nel registro scrive solo `Registro.Scrivi`** (`src/Registro.cs`), per il motore e per la finestra: una riga alla volta, con un lucchetto, senza tenere il file aperto.
- **Gli ordini della finestra sono interi:** la finestra manda cosa ha scelto chi usa il programma (`programma`, nome, scelta) e gli elenchi li cambia il motore, partendo dalla configurazione sul disco e in una scrittura sola. Mai elenchi ricostruiti dalla copia che ha la finestra.
- Non si chiude mai un programma riconoscendolo solo dalla porta che usa: serve anche il percorso.
- In modo `osserva` non si tocca niente.
- I programmi si chiudono solo con le buone (come con la X), mai a forza: potrebbero avere un lavoro da salvare. Vale anche per ComfyUI: prima `/free`, poi la X solo se ha una finestra; altrimenti resta aperto. Una prova conta i punti del motore che chiudono a forza: sono due, e riguardano solo programmi avviati da PlayHush (un comando esterno che non risponde, PresentMon).
- **`Alleggerisci-Ram` non apre mai il gioco:** chi alleggerire si decide in `Da-Alleggerire`, sulla fotografia dei processi e prima di aprirne uno. Restano fuori il gioco, chi l'ha avviato, i suoi figli, la sua cartella, le cartelle di giochi, PlayHush e i protetti.
- I launcher restano protetti: un gioco avviato da un programma rallentato erediterebbe la sua priorità.
- **Memoria impegnata:** l'avviso certo è l'evento 2004 di Windows. La percentuale da sola può ingannare, perché il file di paging può crescere: per questo in partita servono due letture di fila.
- **`Composed: Flip` non è una prova contro un overlay:** con MPO spento è normale (63 partite misurate su 63). Gli overlay si nominano solo con `Sospetto-Overlay`.
- **Profili dei giochi, NVIDIA e RivaTuner:** si legge solo il limite di FPS. Lo stato di HAGS si chiede al driver (`Hags.Leggi`), mai al registro.
- **Limite consigliato (`Consiglio-Limite`):** è solo un testo. Le sue soglie (tre quarti, 40 FPS) sono provvisorie: si confermano o si cambiano con partite misurate, e fino ad allora il README non promette risultati.
- Con MSI Afterburner si legge e si confronta. Mai scrivere tensioni o frequenze.
- Controllo PC non parte durante una partita: la finestra spegne il pulsante e `Esegui-Controlli` risponde senza controllare. Controllo PC non cambia niente da solo. Nel driver NVIDIA scrive solo `Cambia-Nvidia`, dopo la conferma nella finestra: prima salva i valori in `nvidia-prima.json`, poi scrive tutto o niente, poi rilegge. Mai DLSS, profili dei giochi o scritture durante una partita.
- **Quali core (`Maschera-Topologia`):** si leggono da Windows solo se la risposta è chiara (due tipi di core, oppure due cache L3 diverse). In ogni altro caso restano gli ultimi core, come sempre. Oltre 63 thread il limite resta spento. Le maschere si calcolano con i numeri interi (`Maschera-Piena`, `-shl`/`-shr`), mai con `[math]::Pow`: oltre i 53 thread perde dei bit. Si usa l'affinità e non i CPU Sets: nella prova il programma figlio non li ereditava. Sperimentale finché non l'ha provata chi ha un Intel ibrido e un X3D doppio.
- Il limite di core vale solo per chi disturba, passa ai programmi figli e si toglie da tutta la famiglia. Chi è frenato si giudica dal suo consumo, non dal processore totale: altrimenti si accende e si spegne di continuo.
- Nel README si promette solo ciò che è stato misurato. La priorità da sola non aumenta gli FPS.
- I comandi esterni passano da `Comando`: nessuna finestra nera deve comparire sopra il gioco. A finestra nascosta non si leggono i sensori.
- Il consumo di processore si somma per programma, non per processo: col processore pieno ogni singolo processo ne ottiene poco.
- Le soglie di `Trova-Freno` vengono da campioni veri: si cambiano solo con altre misure. Un limite interno al gioco può sembrare il processore: il testo lo deve dire.
- Un campione preso mentre si chiudono programmi si scarta: gli scatti li abbiamo causati noi.
- Quando parte un programma da una cartella di giochi (`Sta-Partendo`) la scheda video si guarda ogni secondo per due minuti, con la stessa soglia. BeamNG durante il caricamento la usa per circa 7 secondi e poi quasi niente per 20: ogni 10 secondi sfuggiva una volta su tre. I programmi sconosciuti si contano sempre a `intervalloSecondi`.
- Dopo Docker, `Spegni-Wsl` spegne la macchina virtuale di WSL solo se `wsl --list --running` risponde bene ed è vuoto. Se resta accesa la spegne Windows dopo circa 50 secondi, con uno scatto di circa 100 ms a partita iniziata.
- PresentMon parte sempre con `--no_track_gpu`: senza, ogni avvio blocca il gioco per 40-50 ms. Il carico della scheda arriva da `Uso-3D` durante il campione e passa da `Carico-Scheda`, che lo riporta alla scala delle soglie.
- La diagnosi si calcola a partita finita o sul campione già letto: niente letture in più mentre si gioca.
- I programmi si chiudono solo con le buone (`src/Chiusura.cs`): niente chiusura forzata. Chi ha ancora una finestra aperta dopo la X sta chiedendo qualcosa, quindi resta. I comandi da terminale non si toccano.
- Niente «trucchi» senza una misura che li giustifichi (pulizia della standby list, timer, core assegnati al gioco, priorità alta al gioco).
- La scheda NVIDIA si legge solo da `Schede.Leggi` (`Stato-Scheda` nel motore): stessa scheda e stessi numeri ovunque. `nvidia-smi` è il ripiego. La memoria usata è quella della v2 di NVML, senza la parte riservata: decide se togliere i modelli AI.
- `ciclo.ps1` finisce solo quando si chiude il programma: gli errori del motore si leggono mentre arrivano (`Ascolta`), mai dopo `Invoke`.
- **Lingue:** il codice ragiona e confronta in italiano; `Lingua.T` traduce solo quando un testo si mostra o si scrive nel registro. Ogni testo nuovo va anche in `src/Inglese.txt`: le prove falliscono se manca. Nomi delle colonne, codici e voci di configurazione non si traducono.
- **Amministratore solo in un punto:** `--permesso-fps`, su richiesta di chi usa il programma, e aggiunge un utente al gruppo S-1-5-32-559. Niente altro va lì dentro.
- **Verso internet c'è un solo collegamento:** PCGamingWiki, aperto nel browser dal clic di chi usa il programma. Niente parte da solo, e il README lo dice. Una prova controlla gli indirizzi presenti nel codice.
- **`--installa` con PlayHush aperto:** lo fa uscire con ordine e lo riapre nascosto; con `in-gioco.flag` presente non lo tocca. Nelle prove ogni cartella `--base` ha il suo nome, così la copia vera non riceve mai l'ordine di uscire.
- **Disinstallando** si cancellano solo i file del programma, per nome. Mai cartelle intere: può esserci roba di altri.
- Nessun dato personale nella repository: nomi, percorsi del PC, configurazioni vere.

## Regole tecniche
- File `.ps1` in **UTF-8 con BOM e fine riga CRLF**, compatibili con **Windows PowerShell 5.1**. C# fino alla **versione 5**: è quella del compilatore incluso in Windows.
- Immagini del README: `PlayHush.exe --foto cartella` (aggiungi `--chiaro` per il tema chiaro, `--lingua en` per l'inglese). Usano solo dati inventati.
- Dopo ogni modifica esegui tutte le prove (meno di un minuto: le tre parti girano insieme, `-Parte funzioni|programma|giro` ne esegue una sola). Usano solo una cartella temporanea:
  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File prove.ps1
  ```
