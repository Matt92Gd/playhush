<p align="center">
  <img src="docs/icona.png" width="96" alt="Icona di Modalità Gioco">
</p>

<h1 align="center">Modalità Gioco</h1>

<p align="center">
  <strong>Avvii un gioco e il PC lavora per lui. Lo chiudi e torna tutto com'era.</strong><br>
  Processore, memoria video, RAM, programmi in background e profilo della scheda video, in automatico. Con le misure per vedere se serve davvero.
</p>

<p align="center">
  <a href="https://github.com/Matt92Gd/modalita-gioco-ai/releases/latest"><img src="https://img.shields.io/github/v/release/Matt92Gd/modalita-gioco-ai?style=flat-square&label=versione" alt="Ultima versione"></a>
  <img src="https://img.shields.io/badge/Windows-10%20%2F%2011-0ea5e9?style=flat-square" alt="Windows 10 e 11">
  <img src="https://img.shields.io/badge/Amministratore-non%20serve-10b981?style=flat-square" alt="Non serve essere amministratore">
  <a href="https://github.com/Matt92Gd/modalita-gioco-ai/actions/workflows/controlli.yml"><img src="https://img.shields.io/github/actions/workflow/status/Matt92Gd/modalita-gioco-ai/controlli.yml?style=flat-square&label=prove" alt="Esito delle prove automatiche"></a>
</p>

<p align="center">
  <a href="https://github.com/Matt92Gd/modalita-gioco-ai/releases/latest"><strong>Scarica</strong></a>
  &nbsp;·&nbsp;
  <a href="#-anteprima">Anteprima</a>
  &nbsp;·&nbsp;
  <a href="#-installazione-rapida">Installazione</a>
  &nbsp;·&nbsp;
  <a href="#-funzioni-principali">Funzioni</a>
  &nbsp;·&nbsp;
  <a href="#-come-funziona">Come funziona</a>
  &nbsp;·&nbsp;
  <a href="#-configurazione">Configurazione</a>
  &nbsp;·&nbsp;
  <a href="#-dati-e-privacy">Privacy</a>
</p>

---

Browser, sincronizzazioni, launcher, aggiornamenti, modelli AI: mentre giochi continuano tutti a chiedere processore e memoria. Modalità Gioco li mette in fila **dopo** il gioco, senza chiuderli, e alla fine rimette ognuno esattamente com'era.

## 📸 Anteprima

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/panoramica-chiaro.png">
    <img src="docs/panoramica.png" width="100%" alt="Panoramica durante una partita: scheda video, memoria video, processore, RAM, elenco degli interventi fatti e FPS misurati">
  </picture>
</p>
<p align="center"><sub><b>Panoramica.</b> Cosa sta succedendo e cosa è stato fatto per la partita in corso.</sub></p>

| Programmi | Partite | Controllo PC |
| :---: | :---: | :---: |
| <img src="docs/programmi.png" alt="Elenco dei programmi con la scelta di cosa fare mentre giochi"> | <img src="docs/partite.png" alt="Confronto con e senza interventi e cronologia delle partite"> | <img src="docs/controllopc.png" alt="Controllo di schermo, scheda video, RAM e Windows"> |
| Decidi tu per ognuno | Con e senza, a confronto | Le perdite nascoste |

<p align="center"><sub>Giochi, programmi e numeri delle immagini sono inventati: non sono risultati promessi.</sub></p>

## 📥 Installazione rapida

1. Scarica **`ModalitaGioco.exe`** dall'[ultima versione](https://github.com/Matt92Gd/modalita-gioco-ai/releases/latest) e mettilo in una cartella che non sposterai.
2. Aprilo: è un solo file, non installa niente.
3. In **Impostazioni** accendi **Avvia con Windows**. Da lì in poi resta vicino all'orologio e parte da solo quando giochi.

Per toglierlo: spegni **Avvia con Windows**, clic destro sull'icona → **Esci**, poi cancella il file.

> [!NOTE]
> - **Serve:** Windows 10 o 11 aggiornato. Nient'altro da installare.
> - **Avviso di Windows:** il file non ha una firma digitale a pagamento, quindi SmartScreen può segnalarlo. Confronta il codice SHA-256 scritto nella pagina della versione, oppure [crealo da te dal codice](#-sviluppo-e-prove).
> - **Scheda NVIDIA:** consigliata. Con altre schede restano attivi gli interventi su processore, RAM e programmi, ma non le letture e i controlli della scheda video.

## ✨ Funzioni principali

**Dà la precedenza al gioco**
- **Programmi in background:** passano tutti dopo il gioco, senza chiuderli. Audio, chat vocale, periferiche, launcher, VPN, anti-cheat e Windows non si toccano.
- **Chi esagera:** se il processore è carico, chi ne usa troppo scende all'ultimo posto finché non si calma.
- **Scelta tua:** per ogni programma decidi se passa dopo il gioco, resta com'è, o si chiude e poi si riapre.
- **RAM:** libera quella che i programmi scelti da te tengono ferma.

**Sfrutta la scheda video**
- **Profilo di MSI Afterburner:** a ogni partita controlla che il tuo profilo, per esempio un undervolt, sia davvero applicato: potenza, memoria e curva punto per punto.
- **Limiti nascosti:** si accorge se la potenza è rimasta bassa per sbaglio.
- **Memoria video:** se usi l'AI sul PC, toglie i modelli di Ollama e ComfyUI. Dopo due partite conosce il gioco e toglie solo quelli che non ci stanno.

**Trova le prestazioni perse**
- **Controllo PC:** schermo a frequenza bassa, RAM senza EXPO o XMP, Resizable BAR spento, scheda in uno slot lento, dischi pieni. Legge soltanto: decidi tu cosa cambiare.

**Rimette tutto a posto e misura**
- **A prova di spegnimento:** segna su disco cosa cambia prima di farlo. Se salta la corrente, sistema al riavvio.
- **FPS veri:** medi, 1% più lento e scatti, fotogramma per fotogramma.
- **Con e senza:** in modo *Alterna* interviene una partita sì e una no, poi confronta. Se la differenza non c'è, lo scrive.

## 🧭 Come funziona

```mermaid
flowchart LR
  A["Ogni 10 secondi<br>c'è un gioco?"] -->|sì| B["Segna su disco<br>lo stato di prima"]
  B --> C["Precedenza al gioco:<br>processore, RAM, video"]
  C --> D["Misura mentre giochi"]
  D -->|gioco chiuso| E["Salva la partita"]
  E --> F["Aspetta 60 secondi"]
  F -->|gioco riaperto| D
  F --> G["Rimette tutto<br>com'era"]
```

**Come riconosce un gioco.** Guarda quanto ogni programma usa la parte 3D della scheda video. Se sta in una cartella di giochi (Steam, Epic e Xbox le trova da solo) basta il 10%. Se è sconosciuto, deve superare il 35% per tre letture di fila. Se sbaglia, premi **Non è un gioco**.

**Come dà la precedenza.** Abbassa di un gradino la priorità dei tuoi programmi in background: finché il gioco non ha bisogno del processore lavorano come sempre, quando ne ha bisogno passa lui. Chi continua a pesare (più di mezzo core con il processore almeno al 50%) scende all'ultimo gradino, e risale appena si calma.

**Come verifica il profilo della scheda video.** Legge ciò che MSI Afterburner sta applicando in quel momento e lo confronta con il profilo salvato. Se si è perso, può riavviare Afterburner tramite l'attività pianificata che indichi tu; altrimenti ti avvisa. Non cambia mai tensioni o frequenze di sua iniziativa.

**Come evita problemi con gli anti-cheat.** Non apre e non modifica mai il processo del gioco: legge nome, percorso e tempi dagli elenchi di Windows. Non è una garanzia contro ogni anti-cheat, ma è la scelta più prudente.

**Cosa non fa, di proposito.** Niente pulizia della memoria standby, timer di sistema, core riservati, priorità alta al gioco o protezioni di Windows spente. Sono trucchi diffusi, ma senza una misura che ne mostri il vantaggio possono anche peggiorare le cose.

## 🔎 Provare se serve davvero

1. In **Impostazioni** scegli il modo **Alterna**.
2. Gioca almeno 6 partite allo stesso gioco, con le stesse impostazioni e possibilmente nella stessa zona. Contano quelle da 5 minuti in su.
3. Apri **Partite** e guarda *Serve davvero?*

Dà un esito solo con 3 partite per parte, e solo se la peggiore di un gruppo batte la migliore dell'altro. Il vantaggio dipende dal PC: con un processore scarico e memoria libera è normale non vedere differenze.

> [!IMPORTANT]
> Finora il programma è stato provato con le prove automatiche e su un PC vero con una RTX 4070 SUPER, usando un programma video al posto del gioco. Mancano ancora misure su partite lunghe: per questo qui non trovi percentuali di miglioramento.

### Misurare gli FPS

1. Se hai **RivaTuner Statistics Server** (arriva con MSI Afterburner), PresentMon può essere già incluso e viene trovato da solo. Altrimenti scaricalo dalla [pagina ufficiale](https://github.com/GameTechDev/PresentMon/releases) (il file `PresentMon-2…-x64.exe`) e scrivi il percorso in `fotogrammi.presentMon`.
2. Dai al tuo utente il permesso di leggere le prestazioni. Apri PowerShell **come amministratore**, incolla la riga qui sotto e riavvia il PC:

```powershell
Add-LocalGroupMember -SID S-1-5-32-559 -Member $env:USERNAME
```

Per sapere se PresentMon è stato trovato apri **Controllo PC**.

## 📝 Configurazione

Le scelte più comuni sono nella pagina **Impostazioni**. Per le altre: **Impostazioni** → **Apri config.json**, modifica, salva e premi **Rileggi**. Le voci sono tutte facoltative, e se ne sbagli una il programma ti dice quale. Un file di partenza è [`config.esempio.json`](config.esempio.json).

| Voce | A cosa serve | Di base |
| :--- | :--- | :--- |
| `modo` | `attiva`, `osserva` (misura e basta) o `alterna` | `attiva` |
| `cartelleGiochi` | altre cartelle dove tieni i giochi, per esempio `"D:\\Giochi\\*"` | vuoto |
| `escludi` | programmi da non trattare mai come giochi | vuoto |
| `chiudiProgrammi` | programmi da chiudere mentre giochi e riaprire dopo | vuoto |
| `sfondo.attivo` | mette tutti i programmi in background dopo il gioco | `true` |
| `contenitoriDocker` | contenitori da fermare e poi riaccendere | vuoto |
| `comfyui.azione` | `libera` la memoria, `chiudi` (richiede anche `comfyui.percorso`) o `niente` | `libera` |
| `memoriaVideo.giochi` | GB che servono a un gioco, se vuoi deciderli tu: `{ "nomegioco": 8 }` | li impara |
| `alleggerisciRam` | programmi di cui spostare su disco la RAM ferma, senza chiuderli | vuoto |
| `bilanciamento.proteggi` | programmi da non rallentare mai | vuoto |
| `potenza.profiloAfterburner` | profilo di MSI Afterburner che deve essere attivo, da 1 a 5 (0 = nessuno) | `0` |
| `potenza.attivitaAfterburner` | attività pianificata che avvia MSI Afterburner: se il profilo si è perso, viene riavviata | vuoto |
| `pianoEnergia` | codice del piano energetico da usare mentre giochi | non cambia |
| `attesaRipristino` | secondi di attesa dopo la chiusura del gioco | `60` |

<details>
<summary><strong>Tutte le altre voci</strong></summary>

| Voce | A cosa serve | Di base |
| :--- | :--- | :--- |
| `intervalloSecondi` | ogni quanto controlla | `10` |
| `sogliaNoti`, `sogliaSconosciuti` | uso 3D (%) per riconoscere un gioco | `10`, `35` |
| `letturePerEntrare` | letture di fila per un programma sconosciuto | `3` |
| `minutiFermo` | dopo quanto un gioco aperto ma fermo non conta più | `10` |
| `nonGiochi` | percorsi da ignorare anche se stanno tra i giochi | launcher e strumenti |
| `ollama.indirizzo` | dove risponde Ollama (vuoto = ignoralo) | `http://127.0.0.1:11434` |
| `memoriaVideo.margineGB` | memoria video da lasciare libera in più | `1` |
| `rallentaSempre` | programmi a priorità minima per tutta la partita | `ollama`, `com.docker.backend` |
| `alleggerisciComandi` | come `alleggerisciRam`, ma guardando la riga di comando | vuoto |
| `bilanciamento.cpuTotaleMinima`, `.coreMinimi`, `.letture` | quando frenare chi disturba | `50`, `0.5`, `2` |
| `potenza.minimoWatt` | sotto questo limite avvisa (0 = 95% del valore di fabbrica) | `0` |
| `fotogrammi.durataSecondi`, `.ogniSecondi` | quanto dura e ogni quanto si ripete un campione | `60`, `300` |
| `notificaFine` | riepilogo a fine partita | `true` |

</details>

## 🔒 Dati e privacy

- **Niente esce dal PC:** nessun account, nessuna statistica inviata. Parla solo con Ollama e ComfyUI, se li usi, agli indirizzi locali della configurazione.
- **Dove sono i dati:** in `%LOCALAPPDATA%\ModalitaGiocoAI`. Ci trovi configurazione, registro e `partite.csv`, che si apre anche con Excel.
- **File temporanei:** le misure dei fotogrammi si cancellano appena lette.

## 🔧 Sviluppo e prove

Il programma si crea con il compilatore già presente in Windows, senza installare niente:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\compila.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\prove.ps1
```

Le prove usano una cartella temporanea, finti server e un finto gioco. Coprono anche il giro completo: gioco avviato, chiuso, riaperto subito, e programma interrotto a metà. GitHub le ripete a ogni modifica.

<details>
<summary><strong>I file del progetto</strong></summary>

| File | Cosa contiene |
| :--- | :--- |
| `motore.ps1` | riconoscimento, interventi, misure, ripristino e Controllo PC |
| `ciclo.ps1` | ciclo principale e ordini dalla finestra |
| `src/` | programma e finestra (C# e XAML) |
| `compila.ps1` | crea `ModalitaGioco.exe` |
| `prove.ps1` | prove automatiche |
| `config.esempio.json` | configurazione di partenza |
| `AGENTS.md` | regole per chi modifica il codice, persone o AI |

</details>

## 🙏 Crediti

Il codice è scritto da zero, con idee prese da progetti che vale la pena conoscere:

- [Process Lasso](https://bitsum.com/): il rallentamento temporaneo di chi disturba (ProBalance).
- [VramBouncer](https://github.com/lojekq/VramBouncer): la memoria video calcolata gioco per gioco e l'attesa prima del ripristino.
- [PresentMon](https://github.com/GameTechDev/PresentMon): la misura dei fotogrammi. Non è incluso qui.

Progetto indipendente, non collegato a Microsoft, NVIDIA, MSI, Intel, Ollama, ComfyUI o Docker. I marchi sono dei rispettivi proprietari. Il programma è fornito com'è, senza garanzie.
