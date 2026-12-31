<p align="center">
  <img src="docs/icona.png" width="96" alt="Icona di PlayHush">
</p>

<h1 align="center">PlayHush</h1>

<p align="center">
  <strong>Avvii un gioco, il resto fa silenzio. Lo chiudi e torna tutto com'era.</strong><br>
  Tiene liberi per il gioco processore e memoria video, e ti dice quali impostazioni del PC ti fanno perdere FPS. Con le misure per vedere se serve davvero.
</p>

<p align="center">
  <a href="https://github.com/Matt92Gd/playhush/releases/latest"><img src="https://img.shields.io/github/v/release/Matt92Gd/playhush?style=flat-square&label=versione&cacheSeconds=300" alt="Ultima versione"></a>
  <img src="https://img.shields.io/badge/Windows-10%20%2F%2011-0ea5e9?style=flat-square" alt="Windows 10 e 11">
  <img src="https://img.shields.io/badge/Amministratore-non%20serve-10b981?style=flat-square" alt="Non serve essere amministratore">
  <a href="https://github.com/Matt92Gd/playhush/actions/workflows/controlli.yml"><img src="https://img.shields.io/github/actions/workflow/status/Matt92Gd/playhush/controlli.yml?style=flat-square&label=prove&cacheSeconds=300" alt="Esito delle prove automatiche"></a>
</p>

<p align="center"><b>Italiano</b> · <a href="README.en.md">English</a></p>

<p align="center">
  <a href="https://github.com/Matt92Gd/playhush/releases/latest"><strong>Scarica</strong></a>
  &nbsp;·&nbsp;
  <a href="#-a-cosa-serve">A cosa serve</a>
  &nbsp;·&nbsp;
  <a href="#-novità">Novità</a>
  &nbsp;·&nbsp;
  <a href="#-anteprima">Anteprima</a>
  &nbsp;·&nbsp;
  <a href="#-installazione-rapida">Installazione</a>
  &nbsp;·&nbsp;
  <a href="#-funzioni-principali">Funzioni</a>
  &nbsp;·&nbsp;
  <a href="#-quanto-serve-davvero">Misure</a>
  &nbsp;·&nbsp;
  <a href="#-come-funziona">Come funziona</a>
  &nbsp;·&nbsp;
  <a href="#-configurazione">Configurazione</a>
  &nbsp;·&nbsp;
  <a href="#-dati-e-privacy">Privacy</a>
</p>

---

## 🎯 A cosa serve

**PlayHush dedica il PC al gioco, da solo, ogni volta che giochi.** Browser, conversioni video, sincronizzazioni e modelli AI usano lo stesso processore e la stessa memoria del gioco. PlayHush li fa passare in secondo piano finché giochi, poi ti restituisce il PC come l'avevi lasciato.

1. **Avvii il gioco:** lo riconosce, libera processore e memoria video e chiude i programmi che hai scelto tu.
2. **Giochi:** resta di guardia. Se qualcosa comincia a pesare a metà partita, lo frena in pochi secondi.
3. **Chiudi il gioco:** riapre i programmi, rimette tutto com'era e ti mostra com'è andata la partita.

**Perché usarlo**

- **Giochi e basta:** niente programmi da chiudere prima e riaprire dopo.
- **Prestazioni protette:** il gioco mantiene i suoi FPS anche se il PC ha altro da fare. Nelle misure, con due conversioni video in corso, è passato da 53,6 a 77,7 FPS: quasi quelli del PC libero.
- **Trova gli FPS che stai già perdendo:** un limite dimenticato, uno schermo rimasto a 60 Hz, la RAM sotto la sua velocità.
- **Sai cosa frena i tuoi giochi:** a fine partita vedi FPS, scatti e un consiglio su cosa cambiare.
- **Tutto torna com'era:** anche se salta la corrente a metà partita.

**Quanti FPS aspettarsi.** Più il PC è occupato, più si sente la differenza. A PC libero gli FPS sono già quelli che la tua scheda video può dare, e PlayHush resta di guardia per conservarli. [Qui ci sono tutte le misure](#-quanto-serve-davvero).

**Prima di fidarti, tre cose da sapere**

- **Cosa è misurato:** per ora un solo PC e un solo gioco. A PC libero la differenza è zero. A PC occupato il limite di core ha riportato gli FPS medi da 53,6 a 77,7. La priorità da sola non ha dato niente.
- **Cosa non è ancora misurato:** il limite di FPS consigliato e la scelta dei core letta da Windows. Ci sono, ma senza numeri che li confermino.
- **Cosa non fa:** non apre e non modifica il processo del gioco e non ci mette dentro DLL. Non chiede i permessi di amministratore, tranne uno facoltativo per misurare gli FPS. Non alza la priorità del gioco e non tocca timer o memoria di Windows. Non cambia tensioni o frequenze della scheda video. Nel registro di Windows scrive solo la voce che serve a disinstallarlo.

## 🆕 Novità

**Nella 6.6:**

- **Sperimentale, quali core:** chi disturba il gioco va sui core a basso consumo (Intel ibridi) o su quelli senza la cache in più (AMD X3D doppi), letti da Windows. Se la risposta non è chiara resta il metodo di prima. Non è ancora provata su quei processori.
- **PCGamingWiki:** nei dettagli di una partita un pulsante cerca il gioco su quel sito. Parte solo se lo premi.
- **Aggiornamenti silenziosi:** se PlayHush viene aggiornato mentre è aperto si chiude, si aggiorna e riparte da solo. Se stai giocando aspetta il prossimo avvio.

**Dalla 6.5:**

- **Andatura:** il rapporto dice tra quali valori sono stati gli FPS per 8 secondi su 10. Se con G-Sync un gioco cambia molto ritmo per due partite di fila, propone un limite di FPS che ha retto quasi sempre. È un consiglio: PlayHush non lo scrive da nessuna parte.

**Dalla 6.4:**

- **Memoria impegnata:** RAM e file di paging possono finire insieme anche con della RAM libera, e allora i programmi si chiudono da soli. Controllo PC dice se Windows l'ha segnalato negli ultimi 7 giorni e chi ne teneva di più. In partita avvisa quando sta per succedere.
- **Limiti di FPS del singolo gioco:** se il limite sta nel profilo NVIDIA o RivaTuner di quel gioco, il rapporto lo riconosce e dice dove toglierlo. Li legge soltanto.
- **Pianificazione GPU (HAGS):** ne parla solo quando serve, cioè se è spenta su una scheda con la Frame Generation di NVIDIA, o se su una scheda fino a 8 GB una partita ha riempito la memoria video.
- **Scatti senza una causa chiara:** il rapporto nomina, una volta per gioco, i programmi aperti che possono disegnare sopra al gioco. È un sospetto da provare, non una diagnosi.

**Dalla 6.3:**

- **Menu più utile vicino all'orologio:** clic destro sull'icona e vedi il gioco in corso con gli FPS, apri l'ultima partita o Controllo PC, cambi modo.
- **Pausa di un'ora:** poi PlayHush riprende da solo. Oppure resta in pausa finché non riprendi tu.
- **Stabilità del PC:** Controllo PC dice se negli ultimi 7 giorni Windows ha annotato blocchi del driver video, schermate blu, errori hardware o spegnimenti improvvisi. Comodo prima e dopo un overclock.
- **Due avvisi in più:** un programma che svuota di continuo la memoria, e un aggiornamento di Windows che aspetta il riavvio.

<p align="center"><img src="docs/menu.png" alt="Menu vicino all'orologio: gioco in corso con gli FPS, Apri, Ultima partita, Controllo PC, Modo, Pausa, Non è un gioco, Esci"></p>

**Dalla 6.2:**

- **Riconosce prima i giochi:** appena parte qualcosa da una cartella di giochi, controlla ogni secondo invece di ogni 10.
- **Due scatti in meno:** sistemati quello durante la misura degli FPS e quello dopo la chiusura di Docker.
- **Dischi:** avvisa se il driver NVIDIA scrive troppo sull'SSD, e dice se un disco USB si è scollegato ed è tornato da solo.

**Dalla 6.1:** chi si prende il processore mentre giochi viene frenato in pochi secondi, invece di circa 30.

**Dalla 6.0:**

- **Si installa come ogni altro programma:** menu Start, disinstallazione dalle impostazioni di Windows, niente permessi di amministratore. Oppure si usa senza installarlo.
- **Guida iniziale:** tre schermate brevi per capire cosa fa e scegliere cosa può fare.
- **FPS senza preparativi:** PresentMon di Intel è incluso e il permesso di Windows si dà con un pulsante.
- **Italiano e inglese:** finestra, avvisi, consigli e registro. Si cambia quando vuoi in Impostazioni.
- **Aggiornamenti semplici:** apri il file nuovo e lui aggiorna quello installato. Impostazioni e partite restano.

<p align="center"><img src="docs/guida.png" width="80%" alt="Prima schermata della guida iniziale, con la scelta della lingua e il pulsante Installa"></p>

Tutte le versioni sono in [NOVITA.md](NOVITA.md).

## 📸 Anteprima

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="docs/panoramica-chiaro.png">
    <img src="docs/panoramica.png" width="100%" alt="Panoramica durante una partita: scheda video, memoria video, processore, RAM, elenco degli interventi fatti e FPS misurati">
  </picture>
</p>
<p align="center"><sub><b>Panoramica.</b> Cosa sta succedendo e cosa è stato fatto per la partita in corso.</sub></p>

| Programmi | Partite | Consigli NVIDIA |
| :---: | :---: | :---: |
| <img src="docs/programmi.png" alt="Elenco dei programmi con la scelta di cosa fare mentre giochi"> | <img src="docs/partite.png" alt="Confronto con e senza interventi e cronologia delle partite"> | <img src="docs/consigli.png" alt="Controllo PC: consigli per il Pannello NVIDIA e conferma prima di applicarli, con i valori di prima e dopo"> |
| Decidi tu per ognuno | Con e senza, a confronto | Com'è, come converrebbe, perché |

<p align="center"><sub>Giochi, programmi e numeri delle immagini sono inventati: non sono risultati promessi.</sub></p>

## 📥 Installazione rapida

1. Scarica **`PlayHush.exe`** dall'[ultima versione](https://github.com/Matt92Gd/playhush/releases/latest) e aprilo.
2. Premi **Installa** e segui i tre passi della guida. Lo ritrovi nel menu Start.
3. Accendi **Avvia con Windows**. Da lì in poi resta vicino all'orologio e parte da solo quando giochi.

**Senza installarlo:** scegli *Usa senza installare*. È un solo file e funziona allo stesso modo.

**Per aggiornarlo:** scarica il file nuovo e aprilo, al resto pensa lui. Impostazioni e partite restano.

**Per toglierlo:** Impostazioni di Windows → App → App installate → PlayHush → Disinstalla. Ti chiede se cancellare anche impostazioni e cronologia. Se lo usi senza installarlo: spegni **Avvia con Windows**, clic destro sull'icona → **Esci**, poi cancella il file.

> [!NOTE]
> - **Serve:** Windows 10 o 11 aggiornato. Nient'altro da installare, e non serve essere amministratore.
> - **Avviso di Windows:** il file non ha una firma digitale a pagamento, quindi SmartScreen può segnalarlo. Confronta il codice SHA-256 scritto nella pagina della versione, oppure [crealo da te dal codice](#-sviluppo-e-prove).
> - **Da dove viene il file:** dalla 5.4 lo crea GitHub dal codice pubblico. Con [GitHub CLI](https://cli.github.com/) lo controlli così: `gh attestation verify PlayHush.exe --repo Matt92Gd/playhush`
> - **Scheda NVIDIA:** consigliata. Con altre schede restano attivi gli interventi su processore, RAM e programmi, ma non le letture e i controlli della scheda video.

## ✨ Funzioni principali

**Tiene liberi processore e memoria per il gioco**
- **Pochi core a chi esagera:** se il processore è carico, i programmi pesanti lavorano solo sugli ultimi 2 core finché giochi. Poi li riprendono tutti. È l'intervento sul processore che nelle misure ha fatto la differenza.
- **Memoria video:** se usi l'AI sul PC, toglie i modelli di Ollama e ComfyUI. Dopo due partite conosce il gioco e toglie solo quelli che non ci stanno.
- **Programmi in background:** passano dopo il gioco, senza chiuderli. Aiuta quando il processore è conteso, da solo non aumenta gli FPS. Audio, chat vocale, periferiche, launcher, VPN, anti-cheat e Windows non si toccano.
- **Scelta tua:** per ogni programma decidi se passa dopo il gioco, resta com'è, o si chiude e poi si riapre.
- **Chiude quello che non serve**, se lo accendi: i programmi con una finestra aperta escono e tornano dopo la partita, anche quelli installati in futuro. Mai a forza: chi ha qualcosa da salvare, scarica o lavora resta aperto. I browser riaprono le schede di prima, tranne le finestre in incognito. Le finestre nere che compaiono durante le chiusure vengono nascoste: può restare un lampo.
- **RAM:** libera quella che i programmi scelti da te tengono ferma.

**Trova le prestazioni perse** (pagina Controllo PC: niente cambia da solo, decidi tu)
- **Consigli per il Pannello NVIDIA:** per ogni voce il valore di adesso, quello consigliato e il motivo. Scegli tu l'obiettivo: massimi FPS, equilibrato o qualità. **Applica** ti mostra cosa cambia, aspetta la conferma e salva i valori di prima; **Torna a prima** li rimette.
- **Schermo:** frequenza bassa, limite di FPS dimenticato in RivaTuner o nel Pannello NVIDIA, G-Sync acceso ma saltato dal gioco, MPO spento.
- **Dischi USB:** avvisa se il disco dei giochi si è scollegato o ha dato errori negli ultimi 7 giorni, anche quando avvii un gioco che sta lì sopra. Dice anche se è tornato da solo in pochi secondi.
- **Scritture del driver NVIDIA:** avvisa se il driver scrive GB all'ora sull'SSD invece dei soliti MB, con qualsiasi versione.
- **Stabilità:** legge dal registro eventi di Windows blocchi del driver video, schermate blu, errori hardware e spegnimenti improvvisi degli ultimi 7 giorni. Lo fa solo quando apri la pagina.
- **Memoria impegnata:** avvisa se RAM e file di paging insieme sono quasi finiti, adesso o negli ultimi 7 giorni.
- **Resto del PC:** RAM senza EXPO o XMP, Resizable BAR spento, scheda in uno slot lento, dischi pieni.

**Controlla la scheda video**
- **Profilo di MSI Afterburner:** a ogni partita controlla che il tuo profilo, per esempio un undervolt, sia davvero applicato: potenza, memoria e curva punto per punto.
- **Potenza:** si accorge se è rimasta bassa per sbaglio.

**Rimette tutto a posto e misura**
- **A prova di spegnimento:** segna su disco cosa cambia prima di farlo. Se salta la corrente, sistema al riavvio.
- **FPS misurati:** medi, 1% più lento e scatti, fotogramma per fotogramma. Le misure fatte mentre si chiudono dei programmi si scartano.
- **Andatura:** tra quali valori sono stati gli FPS per 8 secondi su 10, e un limite consigliato se cambiano troppo ritmo.
- **Cosa frenava:** a fine partita dice se era la scheda video, il processore, la memoria video o un limite di FPS, con un solo consiglio.
- **Prima e dopo:** scrivi cosa hai cambiato, rigiochi, e confronta. Se la differenza è troppo piccola, lo dice.
- **Fotogrammi generati:** con PresentMon 2.4 o più recente separa gli FPS veri da quelli della Frame Generation, nei giochi che usano NVIDIA Reflex.
- **RAM:** se durante la partita sta per finire, avvisa e dice quali programmi ne usano di più. Controlla anche la memoria impegnata, che può finire prima.
- **Controller:** se si scollega mentre giochi, il rapporto dice a che ora. Vale per quelli via cavo USB o con ricevitore USB.
- **Con e senza:** in modo *Alterna* interviene una partita sì e una no, poi confronta. Se la differenza non c'è, lo scrive.

## 📊 Quanto serve davvero

Misure con PresentMon su un solo PC (Ryzen 7 7800X3D, RTX 4070 SUPER, 1440p) e un solo gioco, BeamNG.drive, nella stessa scena. Campioni di pochi secondi: danno un'idea, non sono una promessa.

| Situazione | FPS medi | 1% più lento |
| :--- | ---: | ---: |
| PC libero, programma spento | 78,2 | 69,8 |
| PC libero, programma acceso | 78,2 | 70,5 |
| Due conversioni video insieme al gioco | 53,6 | 49,1 |
| Le stesse, solo con la priorità più bassa | 53,5 | 48,8 |
| **Le stesse, su 2 core** | **77,7** | 63,8 |
| Un modello AI che risponde mentre giochi | 63,9 | 5,3 |
| **Modello AI tolto dalla memoria video** | **78,1** | 70,9 |

- **PC libero:** nessuna differenza, com'è giusto.
- **Priorità da sola:** in questa prova non è servita. Per questo dalla versione 5.1 c'è il limite di core.
- **Il prezzo:** la conversione video va molto più piano finché giochi.
- **Limite di FPS:** sullo stesso PC un vecchio limite di RivaTuner teneva una mappa leggera a 120 FPS invece di 207. Trovarlo vale più di qualsiasi ottimizzazione.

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

**Come riconosce un gioco.** Guarda quanto ogni programma usa la parte 3D della scheda video. Se sta in una cartella di giochi (Steam, Epic e Xbox le trova da solo) basta il 10%, e appena parte un programma da lì controlla ogni secondo per due minuti. Se è sconosciuto, deve superare il 35% per tre letture di fila. Se sbaglia, premi **Non è un gioco**.

**Come dà la precedenza.** Abbassa di un gradino la priorità dei tuoi programmi in background: finché il gioco non ha bisogno del processore lavorano come sempre, quando ne ha bisogno passa lui.

**Come limita chi esagera.** Se il processore è almeno al 50%, chi ne usa più di mezzo thread per due letture di fila (ogni 2 secondi, che diventano 1 appena qualcuno esagera) scende all'ultimo gradino e resta sugli ultimi 2 core. Quando smette di pesare, o quando chiudi il gioco, torna come prima. Al gioco restano sempre almeno 4 core: con meno di 6 core, o con più di 63 thread, il limite non si usa. Per lasciar stare un programma scegli **Lascialo com'è** nella pagina Programmi.

**Come verifica il profilo della scheda video.** Legge ciò che MSI Afterburner sta applicando in quel momento e lo confronta con il profilo salvato. Se si è perso, può riavviare Afterburner tramite l'attività pianificata che indichi tu; altrimenti ti avvisa. Non cambia mai tensioni o frequenze di sua iniziativa.

**Come evita problemi con gli anti-cheat.** Non apre e non modifica il processo del gioco: legge nome, percorso e tempi dagli elenchi di Windows. L'unica eccezione è un programma già frenato che poi si rivela un gioco: gli ridà ciò che gli aveva tolto. Non è una garanzia contro ogni anti-cheat, ma è la scelta più prudente.

**Come tratta le impostazioni NVIDIA.** Le chiede al driver e guarda quelle globali: se hai cambiato qualcosa per un singolo gioco, lì vale quello. Del profilo di un gioco legge solo il limite di FPS, per dirti dove sta. Le scrive solo dopo «Applica» e la tua conferma, e solo quelle dell'elenco: mai il DLSS, mai i profili dei giochi, mai durante una partita. I valori di prima restano in `nvidia-prima.json` finché non premi «Torna a prima». Non serve essere amministratore.

**Cosa non fa, di proposito.** Niente pulizia della memoria standby, timer di sistema, core assegnati al gioco, priorità alta al gioco o protezioni di Windows spente. Sono trucchi diffusi, ma senza una misura che ne mostri il vantaggio possono anche peggiorare le cose.

## 🔎 Provarlo sul tuo PC

1. In **Impostazioni** scegli il modo **Alterna**.
2. Gioca almeno 6 partite allo stesso gioco, con le stesse impostazioni e possibilmente nella stessa zona. Contano quelle da 5 minuti in su.
3. Apri **Partite** e guarda *Serve davvero?*

Dà un esito solo con 3 partite per parte, e solo se la peggiore di un gruppo batte la migliore dell'altro. Il vantaggio dipende dal PC: con un processore scarico e memoria libera è normale non vedere differenze.

> [!IMPORTANT]
> Mancano ancora misure su partite lunghe e su altri PC. Se fai il confronto sul tuo, il risultato che conta è quello.

### Misurare gli FPS

Il programma che li misura, [PresentMon](https://github.com/GameTechDev/PresentMon) di Intel, è già incluso. Windows però chiede un permesso per leggere i fotogrammi:

1. Premi **Dai il permesso**, nella guida iniziale o in **Controllo PC**, e rispondi **Sì** a Windows.
2. Riavvia il PC. Non dovrai rifarlo.

Il pulsante fa una cosa sola: aggiunge il tuo utente al gruppo di Windows «Performance Log Users». È l'unico momento in cui servono i permessi di amministratore, e tutto il resto funziona anche senza.

Se sul PC c'è un PresentMon più recente, per esempio quello di RivaTuner, usa quello.

## 📝 Configurazione

Le scelte più comuni sono nella pagina **Impostazioni**. Per le altre: **Impostazioni** → **Apri config.json**, modifica, salva e premi **Rileggi**. Le voci sono tutte facoltative, e se ne sbagli una il programma ti dice quale. Un file di partenza è [`config.esempio.json`](config.esempio.json).

| Voce | A cosa serve | Di base |
| :--- | :--- | :--- |
| `lingua` | `it` o `en` | quella di Windows |
| `modo` | `attiva`, `osserva` (misura e basta) o `alterna` | `attiva` |
| `cartelleGiochi` | altre cartelle dove tieni i giochi, per esempio `"D:\\Giochi\\*"` | vuoto |
| `escludi` | programmi da non trattare mai come giochi | vuoto |
| `titoli` | nomi leggibili, per esempio `["emulatore=Nome del gioco"]` | vuoto |
| `chiudiProgrammi` | programmi da chiudere mentre giochi e riaprire dopo | vuoto |
| `chiudiAltri` | chiude e poi riapre anche ogni altro programma con una finestra aperta, compresi quelli installati in futuro | spento |
| `sfondo.attivo` | mette tutti i programmi in background dopo il gioco | `true` |
| `contenitoriDocker` | contenitori da fermare e poi riaccendere | vuoto |
| `comfyui.azione` | `libera` la memoria, `chiudi` (libera la memoria e poi gli chiede di uscire, mai a forza: se non ha una finestra resta aperto; richiede anche `comfyui.percorso`) o `niente` | `libera` |
| `memoriaVideo.giochi` | GB che servono a un gioco, se vuoi deciderli tu: `{ "nomegioco": 8 }` | li impara |
| `alleggerisciRam` | programmi di cui spostare su disco la RAM ferma, senza chiuderli | vuoto |
| `bilanciamento.proteggi` | programmi da non rallentare mai | vuoto |
| `bilanciamento.limitaCore` | chi esagera lavora su pochi core finché giochi | `true` |
| `bilanciamento.topologia` | sperimentale: i core lenti si leggono da Windows; con `false` sono sempre gli ultimi | `true` |
| `obiettivo` | consigli NVIDIA da mostrare: `fps`, `equilibrato` o `qualita` | `equilibrato` |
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
| `bilanciamento.coreConcessi` | quanti core lasciare a chi viene frenato | `2` |
| `potenza.minimoWatt` | sotto questo limite avvisa (0 = 95% del valore di fabbrica) | `0` |
| `fotogrammi.durataSecondi`, `.ogniSecondi` | quanto dura e ogni quanto si ripete un campione | `60`, `300` |
| `notificaFine` | riepilogo a fine partita | `true` |

</details>

## 🔒 Dati e privacy

- **Niente esce dal PC da solo:** nessun account, nessuna statistica inviata. Parla solo con Ollama e ComfyUI, se li usi, agli indirizzi locali della configurazione.
- **Un solo collegamento verso internet, e lo premi tu:** nei dettagli di una partita «Cerca il gioco su PCGamingWiki» apre il browser su quel sito. Al sito arriva il nome del gioco, niente altro. Se non lo premi non parte niente.
- **Dove sono i dati:** in `%LOCALAPPDATA%\PlayHush`. Ci trovi configurazione, registro e `partite.csv`, che si apre anche con Excel.
- **Se lo togli:** impostazioni e partite restano, a meno che tu non scelga di cancellarle.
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
| `motore.ps1` | riconoscimento, interventi, misure e ripristino |
| `controllo.ps1` | Controllo PC, dischi e impostazioni NVIDIA |
| `ciclo.ps1` | ciclo principale e ordini dalla finestra |
| `src/` | programma, finestra e installazione (C# e XAML) |
| `src/Inglese.txt` | tutti i testi in inglese, uno per riga |
| `terzi/` | PresentMon di Intel, con la sua licenza |
| `compila.ps1` | crea `PlayHush.exe` |
| `prove.ps1` | prove automatiche |
| `config.esempio.json` | configurazione di partenza |
| `NOVITA.md` | cosa cambia a ogni versione |
| `AGENTS.md` | regole per chi modifica il codice, persone o AI |

</details>

## 📄 Licenza

[MIT](LICENSE): puoi usare, modificare e ridistribuire il codice, tenendo la nota di licenza. Il programma è fornito com'è, senza garanzie.

PresentMon è di Intel Corporation, incluso senza modifiche con la sua [licenza MIT](terzi/PresentMon-LICENSE.txt).

Progetto indipendente, non collegato a Microsoft, NVIDIA, MSI, Intel, Ollama, ComfyUI o Docker. I marchi sono dei rispettivi proprietari.
