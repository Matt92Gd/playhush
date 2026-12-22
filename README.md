<p align="center">
  <img src="docs/icona.png" width="96" alt="Icona di Modalità Gioco AI">
</p>

<h1 align="center">Modalità Gioco AI</h1>

<p align="center">
  <strong>Quando avvii un gioco, toglie l'intelligenza artificiale locale dalla scheda video. Quando chiudi, rimette tutto a posto.</strong><br>
  Per chi sullo stesso PC Windows gioca e usa Ollama, ComfyUI o Docker. E ti dice, con le misure, se è servito davvero.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Windows-10%20%2F%2011-0ea5e9?style=flat-square" alt="Windows 10 e 11">
  <img src="https://img.shields.io/badge/PowerShell-5.1-2563eb?style=flat-square" alt="PowerShell 5.1">
  <img src="https://img.shields.io/badge/Amministratore-non%20serve-10b981?style=flat-square" alt="Non serve essere amministratore">
  <a href="https://github.com/Matt92Gd/modalita-gioco-ai/actions/workflows/controlli.yml"><img src="https://img.shields.io/github/actions/workflow/status/Matt92Gd/modalita-gioco-ai/controlli.yml?style=flat-square&label=prove" alt="Esito delle prove automatiche"></a>
</p>

<p align="center">
  <a href="https://github.com/Matt92Gd/modalita-gioco-ai/archive/refs/heads/main.zip"><strong>Scarica</strong></a>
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

Un modello AI caricato può occupare gran parte della memoria video. Se poi avvii un gioco, la scheda deve spostare i dati nella RAM, molto più lenta, e arrivano gli scatti. Chiudere tutto a mano ogni volta è noioso, e ricordarsi di riaprire lo è ancora di più. Questo programma lo fa da solo.

## 📸 Anteprima

<p align="center">
  <img src="docs/screenshot-rapporto.png" width="100%" alt="Rapporto delle partite con FPS medi, 1% low, scatti al minuto, memoria video, watt e gradi, e sotto il confronto con e senza interventi">
</p>
<p align="center">
  <sub><b>Il rapporto delle partite.</b> Giochi e numeri sono inventati per mostrare la pagina: non sono risultati promessi.</sub>
</p>

Il resto del tempo il programma è solo un'icona vicino all'orologio: verde quando è pronta, arancione mentre giochi, grigia in pausa. Ecco cosa scrive nel registro (da una prova con un programma video al posto del gioco):

```text
GIOCO rilevato: ffplay (3%, cartella di giochi) - modo attiva
  Ollama: tolto embeddinggemma:300m (0.63 GB di memoria video)
  Priorità minima a 5 programmi in background
  RAM libera: da 11.9 a 12.5 GB (alleggeriti 52 programmi, nessuno chiuso)
  Potenza: limite a 220 W, giusto
Gioco chiuso
Ripristino completato
```

## 📥 Installazione rapida

1. [Scarica lo ZIP](https://github.com/Matt92Gd/modalita-gioco-ai/archive/refs/heads/main.zip) ed estrailo in una cartella che non sposterai, per esempio `C:\ModalitaGiocoAI`.
2. Fai doppio clic su **`Installa.bat`**. Se Windows avvisa che il file viene da Internet, puoi aprirlo prima con il Blocco note: sono tre righe.
3. Vicino all'orologio compare un'icona verde. Da ora parte da sola a ogni accensione.

Per toglierlo: **`Disinstalla.bat`**, poi cancella la cartella.

> [!NOTE]
> - **Serve:** Windows 10 o 11. Nient'altro da installare.
> - **Scheda NVIDIA:** consigliata. Con altre schede funziona lo stesso, ma senza controllo di potenza e temperatura e senza scelta dei modelli da tenere.
> - **FPS nel rapporto:** servono PresentMon 2 e un permesso, vedi [Misurare gli FPS](#misurare-gli-fps).

## ✨ Funzioni principali

**Libera il PC per il gioco**
- **Memoria video:** toglie i modelli di Ollama, libera ComfyUI se non sta lavorando, ferma i contenitori Docker che scegli tu.
- **Solo il necessario:** dopo due partite sa quanta memoria usa quel gioco e toglie solo i modelli che non ci stanno.
- **Processore:** se è carico, chiede ai programmi che disturbano di cedere il passo. Audio, voce, registrazione e anti-cheat non si toccano.
- **Potenza:** ti avvisa se la scheda video è rimasta limitata, per esempio da un profilo sbagliato di MSI Afterburner.

**Rimette tutto a posto**
- **Attesa di un minuto:** se il gioco si chiude e lo riavvii subito, non fa avanti e indietro.
- **A prova di spegnimento:** segna su disco cosa ha cambiato prima di farlo. Se salta la corrente, sistema al riavvio.

**Ti dice se serve**
- **Fluidità vera:** FPS medi, 1% low e scatti, misurati fotogramma per fotogramma.
- **Prova con e senza:** in modo *Alterna* interviene una partita sì e una no, poi confronta. Se la differenza non c'è, lo scrive.

## 🧭 Come funziona

```mermaid
flowchart LR
  A["Ogni 10 secondi<br>c'è un gioco?"] -->|sì| B["Segna su disco<br>lo stato di prima"]
  B --> C["Libera memoria video,<br>processore e RAM"]
  C --> D["Misura mentre giochi"]
  D -->|gioco chiuso| E["Rapporto"]
  E --> F["Aspetta 60 secondi"]
  F -->|gioco riaperto| D
  F --> G["Rimette tutto<br>com'era"]
```

**Come riconosce un gioco.** Guarda quanto ogni programma usa la parte 3D della scheda video. Se sta in una cartella di giochi (Steam, Epic e Xbox le trova da solo) basta il 10%. Se è sconosciuto, deve superare il 35% per tre letture di fila. Browser, programmi video e strumenti AI sono esclusi.

**Come sceglie i modelli da togliere.** Confronta la memoria libera con quella che serve al gioco, più 1 GB di margine. Se non basta, toglie i modelli dal più grande finché il gioco ci sta. Se non conosce ancora il gioco, li toglie tutti.

**Come frena chi disturba.** Interviene solo se il processore è almeno al 50% e un programma, sommando tutti i suoi processi, usa più di mezzo core per due letture. Abbassa la priorità di un gradino e la rimette appena il programma si calma.

**Come evita problemi con gli anti-cheat.** Non apre e non modifica mai il processo del gioco: legge nome, percorso e tempi dagli elenchi di Windows. Non è una garanzia contro ogni anti-cheat, ma è la scelta più prudente.

**Cosa non fa, di proposito.** Niente pulizia della memoria standby, timer di sistema, core riservati, priorità alta al gioco o protezioni di Windows spente. Sono trucchi diffusi, ma senza una misura che ne mostri il vantaggio possono anche peggiorare le cose.

## 🔎 Provare se serve davvero

1. Clic destro sull'icona → **Modo** → **Alterna**.
2. Gioca almeno 6 partite allo stesso gioco, con le stesse impostazioni e possibilmente nella stessa zona. Contano quelle da 5 minuti in su.
3. Clic destro → **Apri il rapporto**, sezione *Serve davvero?*

Dà un esito solo con 3 partite per parte, e solo se la peggiore di un gruppo batte la migliore dell'altro. Il vantaggio dipende dal PC: se il gioco ci sta già in memoria e il processore è scarico, è normale non vedere differenze.

> [!IMPORTANT]
> Finora il programma è stato provato con le prove automatiche e su un PC vero con una RTX 4070 SUPER, usando un programma video al posto del gioco. Mancano ancora misure su partite lunghe: per questo qui non trovi percentuali di miglioramento.

### Misurare gli FPS

1. Se hai **RivaTuner Statistics Server** (arriva con MSI Afterburner), PresentMon può essere già incluso e viene trovato da solo. Altrimenti scaricalo dalla [pagina ufficiale](https://github.com/GameTechDev/PresentMon/releases) (il file `PresentMon-2…-x64.exe`) e scrivi il percorso in `fotogrammi.presentMon`.
2. Dai al tuo utente il permesso di leggere le prestazioni. Apri PowerShell **come amministratore**, incolla la riga qui sotto e riavvia il PC:

```powershell
Add-LocalGroupMember -SID S-1-5-32-559 -Member $env:USERNAME
```

Per controllare che tutto sia a posto, senza toccare niente, apri PowerShell nella cartella del programma:

```powershell
powershell -ExecutionPolicy Bypass -File .\modalita-gioco.ps1 -Diagnosi
```

## 📝 Configurazione

Clic destro sull'icona → **Apri la configurazione**. Le modifiche valgono dalla partita successiva. Le voci sono tutte facoltative, e se ne sbagli una il programma ti dice quale.

| Voce | A cosa serve | Di base |
| :--- | :--- | :--- |
| `modo` | `attiva`, `osserva` (misura e basta) o `alterna` | `attiva` |
| `cartelleGiochi` | altre cartelle dove tieni i giochi, per esempio `"D:\\Giochi\\*"` | vuoto |
| `escludi` | programmi da non trattare mai come giochi | vuoto |
| `contenitoriDocker` | contenitori da fermare e poi riaccendere | vuoto |
| `comfyui.azione` | `libera` la memoria, `chiudi` (richiede anche `comfyui.percorso`) o `niente` | `libera` |
| `memoriaVideo.giochi` | GB che servono a un gioco, se vuoi deciderli tu: `{ "nomegioco": 8 }` | li impara |
| `alleggerisciRam` | programmi di cui spostare su disco la RAM ferma, senza chiuderli | vuoto |
| `bilanciamento.proteggi` | programmi da non rallentare mai | vuoto |
| `potenza.attivitaAfterburner` | attività pianificata di MSI Afterburner da riavviare se la potenza è bassa | vuoto |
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

- **Niente esce dal PC:** nessun account, nessuna statistica inviata. Parla solo con Ollama e ComfyUI, agli indirizzi locali della configurazione.
- **Dove sono i dati:** in `%LOCALAPPDATA%\ModalitaGiocoAI`. Ci trovi configurazione, registro e `partite.csv`, che si apre anche con Excel.
- **File temporanei:** le misure dei fotogrammi si cancellano appena lette.

## 🔧 Sviluppo e prove

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\prove.ps1
```

Le prove usano una cartella temporanea, finti server e un finto gioco. Coprono anche il giro completo: gioco avviato, chiuso, riaperto subito, e programma interrotto a metà. GitHub le ripete a ogni modifica.

<details>
<summary><strong>I file del progetto</strong></summary>

| File | Cosa contiene |
| :--- | :--- |
| `modalita-gioco.ps1` | avvio, icona e ciclo principale |
| `motore.ps1` | riconoscimento, interventi, misure e ripristino |
| `rapporto.ps1` | confronto e pagina del rapporto |
| `config.esempio.json` | configurazione di partenza |
| `installa.ps1`, `disinstalla.ps1` | avvio automatico |
| `prove.ps1` | prove automatiche |
| `AGENTS.md` | regole per chi modifica il codice, persone o AI |

</details>

## 🙏 Crediti

Il codice è scritto da zero, con idee prese da progetti che vale la pena conoscere:

- [VramBouncer](https://github.com/lojekq/VramBouncer): la memoria video calcolata gioco per gioco e l'attesa prima del ripristino.
- [Process Lasso](https://bitsum.com/): il rallentamento temporaneo di chi disturba (ProBalance).
- [PresentMon](https://github.com/GameTechDev/PresentMon): la misura dei fotogrammi. Non è incluso qui.

Progetto indipendente, non collegato a Ollama, ComfyUI, Docker, NVIDIA, MSI o Intel. I marchi sono dei rispettivi proprietari. Il programma è fornito com'è, senza garanzie.
