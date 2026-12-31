# Novità

## 6.7.0

**Più sicuro quando qualcosa va storto.** *(English below)* Nessuna funzione nuova: solo correzioni di affidabilità.
- **Il ricordo di cosa è stato cambiato non si perde più.** `in-gioco.flag` si scrive in un file a parte e prende il posto di quello vero solo quando è arrivato sul disco: uno spegnimento a metà lascia intero quello di prima. Se il file risulta rovinato PlayHush ne mette da parte una copia (`in-gioco.flag.illeggibile`) e riparte dall'ultimo ricordo buono, invece di ricominciare da zero. Se il ricordo non si può scrivere, l'intervento che ne dipende non parte.
- **ComfyUI non viene più chiuso a forza.** Con `"azione": "chiudi"` PlayHush prima libera la memoria video, poi gli chiede di uscire come con la X. Se non ha una finestra (per esempio la versione che gira in un terminale) o non si chiude, resta aperto e il registro lo dice.
- **Liberare la RAM non tocca mai il gioco.** Anche se il nome del gioco è tra i programmi da alleggerire (un gioco che gira dentro `javaw`, per esempio), restano fuori lui, chi l'ha avviato, i suoi programmi figli, tutto ciò che sta nella sua cartella e i programmi protetti.
- **Spegnere Windows mentre giochi:** PlayHush salva la partita e basta. Programmi chiusi, Docker e piano energetico tornano a posto al prossimo avvio, invece di essere riaperti mentre Windows sta chiudendo tutto.
- **Pagina Programmi:** due scelte fatte in fretta non si cancellano più a vicenda.
- **Controllo PC non parte durante una partita:** il pulsante è spento finché giochi, per non disturbare il gioco.
- **Processori da 54 a 63 thread:** il limite di core per chi disturba ora funziona anche lì (prima il conto sbagliava e nessuno veniva limitato).
- **Registro:** motore e finestra scrivono nello stesso modo, una riga alla volta, senza più righe perse o mescolate. In inglese mancava la traduzione di «Schermo».
- **Prima versione pubblicata dopo la 6.3:** contiene anche le novità di 6.4, 6.5 e 6.6, che non erano uscite da sole. Sono descritte in [NOVITA.md](https://github.com/Matt92Gd/playhush/blob/main/NOVITA.md).

**In English.** No new features, only reliability fixes. The record of what PlayHush changed (`in-gioco.flag`) is now written atomically and a damaged file is set aside instead of being overwritten; if the record can't be written, PlayHush doesn't step in. ComfyUI is never force-closed any more: with `"azione": "chiudi"` its video memory is freed first, then it's asked to close like with the X, and it stays open if it has no window or doesn't close. Freeing RAM never touches the game, its launcher, its child programs or anything in its folder, even if the game's name is in the list. If Windows shuts down while you play, PlayHush only saves the session and puts everything back at the next start. Two quick choices in the Programs page no longer cancel each other. PC check doesn't start during a session. The core limit now works on processors with 54 to 63 threads. The log is written the same way by the engine and the window, and “Schermo” is now translated. This is the first release since 6.3: it also includes what was new in 6.4, 6.5 and 6.6, described in [NOVITA.md](https://github.com/Matt92Gd/playhush/blob/main/NOVITA.md).

## 6.6.0

**I core giusti per chi disturba, letti da Windows.** *(English below)*
- **Sperimentale: quali core.** Chi disturba il gioco viene spostato su pochi core. Finora erano sempre gli ultimi del processore. Ora PlayHush chiede a Windows quali sono i core a basso consumo (Intel con core di due tipi) o quelli senza la cache in più (AMD X3D doppi), e usa quelli. Se Windows non dà una risposta chiara resta il metodo di prima. Sui processori con core tutti uguali non cambia niente.
- **Non ancora provata su quei processori:** è verificata con processori finti e su un PC con core tutti uguali. Se hai un Intel ibrido o un X3D doppio e vedi qualcosa di strano, metti `"topologia": false` in `bilanciamento` e scrivici.
- **PCGamingWiki:** nei dettagli di una partita c'è «Cerca il gioco su PCGamingWiki». Apre il browser su quel sito, a cui arriva solo il nome del gioco, e parte solo se lo premi.
- **Aggiornato mentre è aperto:** con `--installa` (quello che usano gli installatori automatici) PlayHush si chiude con ordine, si aggiorna e riparte nascosto. Se stai giocando non viene disturbato: la versione nuova parte al prossimo avvio.

**In English.** Experimental: PlayHush now asks Windows which cores are the efficiency cores (hybrid Intel) or the ones without the extra cache (dual-CCD AMD X3D) and moves whatever gets in the way of the game there, instead of always using the last cores. If Windows gives no clear answer, the old method stays. Nothing changes on processors whose cores are all alike. Not yet tested on those processors: set `"topologia": false` under `bilanciamento` to go back. A session's details now have a "Look the game up on PCGamingWiki" button: it opens the site in your browser, only the game's name reaches it, and nothing is sent unless you click. A silent `--installa` while PlayHush is open now closes it cleanly, updates and restarts it hidden; during a game it is left alone and the new version starts next time.

## 6.5.0

**Quanto cambiano di ritmo gli FPS, e un limite consigliato.** *(English below)*
- **Andatura:** il rapporto dice tra quali valori sono stati gli FPS per 8 secondi su 10, contati secondo per secondo. Gli FPS medi e l'1% più lento non lo dicono: misurano i singoli fotogrammi lenti, non i cambi di ritmo. Si calcola a partita finita, senza letture in più.
- **Limite consigliato:** se con G-Sync un gioco cambia molto ritmo per almeno due partite di fila, PlayHush propone un limite di FPS che il gioco ha retto 9 secondi su 10. È un consiglio da provare e confrontare con una nota: PlayHush non lo scrive da nessuna parte. Non lo propone con i fotogrammi generati, con un limite già attivo, sotto i 40 FPS o quando G-Sync probabilmente non lavorava (gioco che passa dal compositore di Windows).
- **Soglie da confermare:** quando un'andatura è «irregolare» è deciso per ora con una regola prudente, da correggere con le partite misurate.

**In English.** The report now shows the range the FPS stayed in for 8 seconds out of 10, counted second by second: something average FPS and 1% low don't tell you. If a game's pace keeps changing a lot with G-Sync for at least two sessions in a row, PlayHush suggests an FPS limit the game held 9 seconds out of 10. It's only a suggestion to try and compare with a note: PlayHush never writes it anywhere, and it stays quiet with generated frames, an active limit or below 40 FPS.

## 6.4.0

**Quattro cause nascoste in più, tutte in sola lettura.** *(English below)*
- **Memoria impegnata:** RAM e file di paging possono finire insieme anche con della RAM libera, e allora i programmi si chiudono da soli. Controllo PC dice se Windows l'ha segnalato negli ultimi 7 giorni e chi ne teneva di più. In partita avvisa una volta sola, e solo se resta al 95% per due letture di fila.
- **Limiti di FPS del singolo gioco:** il rapporto riconosce anche quelli messi nel profilo NVIDIA o RivaTuner di quel gioco, e dice dove toglierli. PlayHush li legge e basta.
- **Pianificazione GPU (HAGS):** lo stato si chiede al driver, perché nel registro di Windows può mancare. Ne parla solo se è spenta su una scheda con la Frame Generation di NVIDIA, o se su una scheda fino a 8 GB una partita recente ha riempito la memoria video.
- **Scatti senza una causa chiara:** se memoria e processore non li spiegano, il rapporto nomina i programmi aperti che possono disegnare sopra al gioco. Una volta per gioco, e come sospetto da provare.
- **README:** sistemato il collegamento alle novità.

**In English.** Four more hidden causes, all read-only. The PC check tells you whether Windows almost ran out of RAM and page file together in the last 7 days, and what was holding the most; during a session it warns once if that's about to happen. The report now recognizes FPS limits set in a game's own NVIDIA or RivaTuner profile. GPU scheduling (HAGS) is mentioned only when it matters: off on a card with Frame Generation, or on with up to 8 GB of video memory that a recent session filled. When stutters have no clear cause, the report names, once per game, the open programs that can draw over it.

## 6.3.0

**Un menu più utile vicino all'orologio, e un controllo della stabilità.** *(English below)*
- **Menu nuovo:** mentre giochi mostra il gioco e gli FPS. Da lì apri l'ultima partita e Controllo PC, cambi modo e, se serve, dici «Non è un gioco». Ha gli stessi colori della finestra.
- **Pausa di un'ora:** riprende da sola. Resta anche la pausa che finisce quando lo decidi tu.
- **Stabilità del PC, in Controllo PC:** dice se negli ultimi 7 giorni Windows ha annotato blocchi del driver video, schermate blu, errori hardware o spegnimenti improvvisi. Utile prima e dopo un overclock. Si legge solo in quella pagina.
- **Due avvisi in più:** un programma che svuota di continuo la memoria, e un aggiornamento di Windows che aspetta il riavvio.
- **Avviso su G-Sync più chiaro:** dice che riguarda l'ultima partita e si aggiorna dopo la prossima. Il pulsante compare solo se quell'impostazione di Windows può servire.

**In English.** A more useful tray menu: it shows the game and FPS, opens your last session and the PC check, changes mode, and can pause PlayHush for one hour. The PC check page now tells you whether Windows recorded graphics driver crashes, blue screens, hardware errors or sudden shutdowns in the last 7 days, and warns about memory cleaners and pending Windows restarts.

## 6.2.0

**Due controlli in più sui dischi, in Controllo PC.** *(English below)*
- **Scritture del driver NVIDIA:** alcuni driver scrivono di continuo su un file di log e consumano l'SSD. PlayHush guarda quanto scrivono, non la versione, quindi vale anche per i driver futuri. Legge una volta all'ora, mai mentre giochi, e avvisa solo se si passa da pochi MB a diversi GB all'ora.
- **Dischi USB che si scollegano:** se il disco è tornato da solo in pochi secondi lo dice, e consiglia di cambiare prima il cavo e poi la porta.
- **Niente più scatto ogni 5 minuti:** quando PlayHush misurava gli FPS, il gioco si bloccava per 40-50 millesimi di secondo. Ora la misura parte senza farsi notare.
- **Riconosce prima i giochi:** se un gioco usava poco la scheda video mentre caricava, PlayHush poteva accorgersene anche dopo un minuto, a partita iniziata. Ora, appena parte qualcosa da una cartella di giochi, controlla ogni secondo.
- **Docker non dà più uno scatto a partita iniziata:** circa 50 secondi dopo la chiusura di Docker, Windows spegneva la sua macchina virtuale e il gioco si bloccava per circa un decimo di secondo. Ora si spegne subito, di solito mentre il gioco carica, e solo se non la usa nessun altro.
- **Steam resta al suo posto:** PlayHush chiudeva la finestra di Steam, che si riapriva da sola dopo un secondo e poteva finire davanti al gioco. Ora non la tocca.

**In English.** Two more drive checks in the PC check page. PlayHush now notices when the NVIDIA driver keeps writing gigabytes to your SSD: it looks at how much is written, not at the driver version, so it works with future drivers too. It reads once an hour, never while you play. For USB drives that disconnect, it now says when the drive came back on its own within seconds, and suggests changing the cable first, then the port. Two fixes: measuring FPS no longer freezes the game for 40-50 ms every five minutes, and Steam's window is left alone (it used to reopen by itself, sometimes in front of the game). Games are now recognised sooner: as soon as something starts from a game folder, PlayHush checks every second instead of every ten. When it closes Docker, it also shuts down the idle WSL virtual machine right away, unless something else is using it: Windows used to do it about 50 seconds later, with a visible hitch in the middle of the game.

## 6.1.0

**Reagisce prima a chi disturba, ed è più solido.** *(English below)*
- **Freno più rapido:** mentre giochi controlla ogni 2 secondi, invece di 10, chi usa troppo processore, e ogni secondo appena qualcuno esagera. Legge l'elenco che Windows tiene già pronto, senza aprire nessun programma.
- **Scheda NVIDIA giusta:** se ce n'è più di una, legge quella che gestisce lo schermo; a pari merito quella con più memoria.
- **Meno programmi avviati mentre giochi:** potenza, temperatura e memoria video si leggono dal driver. `nvidia-smi` resta come riserva.
- **Memoria video più precisa:** finestra e motore usano lo stesso calcolo, e quella riservata al driver non conta più come occupata.
- **Aggiornamento più sicuro:** la versione di prima resta da parte finché quella nuova non è al suo posto.
- **Errori visibili:** quelli interni finiscono nel registro appena succedono, una volta sola ciascuno.

**In English.** While you play, programs hogging the processor are now checked every 2 seconds instead of 10, so they are held back sooner. With more than one NVIDIA card it now reads the one driving the display. Power, temperature and video memory come straight from the driver, with `nvidia-smi` only as a fallback, and memory reserved by the driver no longer counts as used. Updates keep the previous version until the new one is in place, and internal errors go to the log as they happen.

## 6.0.0

**PlayHush ora è un programma completo: si installa, si spiega da solo e parla anche inglese.** *(English below)*
- **Installazione normale:** al primo avvio scegli Installa. Lo trovi nel menu Start e lo togli dalle impostazioni di Windows, come ogni altro programma. Non serve essere amministratore. Se preferisci, si usa ancora senza installarlo.
- **Aggiornarsi è più semplice:** apri il file nuovo e lui propone di aggiornare quello installato. Impostazioni e partite restano.
- **Guida iniziale:** tre schermate brevi. Cosa fa, cosa può fare mentre giochi, cosa scegli tu.
- **FPS senza preparativi:** PresentMon di Intel è incluso. Il permesso che Windows chiede per misurare si dà con un pulsante, una volta sola, e vale dopo un riavvio.
- **Italiano e inglese:** all'inizio segue la lingua di Windows, poi la cambi in Impostazioni. Cambiano finestra, avvisi, consigli e registro.

Riconoscimento dei giochi, interventi e misure non cambiano.

**Se usi già la 5.x:** clic destro sull'icona vicino all'orologio, **Esci**, poi apri il file nuovo e premi Installa da Impostazioni.

**In English.** PlayHush now installs like any other program (no administrator rights), shows a three-step welcome guide, includes Intel's PresentMon with a one-click permission for FPS measurement, and is available in English and Italian. Game detection, changes and measurements work as before. If you use 5.x, quit it from the icon next to the clock before opening the new file.

## 5.6.0

**Faccia nuova, e i consigli NVIDIA adesso si possono applicare.**
- **Applica:** in Controllo PC scegli Massimi FPS, Equilibrato o Qualità. Vedi cosa cambierebbe, prima e dopo, e non succede niente finché non confermi. Poi il programma rilegge il driver per controllare.
- **Torna a prima:** i valori di partenza vengono salvati su disco prima della modifica e si rimettono con un pulsante, anche dopo un riavvio.
- **Confini:** cambia solo le impostazioni globali dell'elenco, mai i profili dei singoli giochi, il DLSS o il suo modello. Mai mentre giochi, mai da solo.
- **Icona nuova:** un controller che dorme. Vicino all'orologio ti dice lo stato: occhi aperti quando aspetta, chiusi e color rame mentre giochi, grigio se è in pausa.
- **Icone del menu** disegnate apposta, nello stesso stile del controller.
- **Panoramica più calma:** gli FPS sono il numero grande; scheda video, memoria, processore e RAM hanno un'onda sottile dell'ultimo minuto. Quando non giochi, accanto agli FPS vedi l'andamento delle ultime partite allo stesso gioco (ne servono almeno 3).
- **Tutte le pagine** hanno linee sottili al posto dei riquadri e un solo colore d'accento, il rame. Tema chiaro e scuro seguono Windows come prima.
- **Gli avvisi si notano di più:** ciò che va bene resta discreto, ciò che non va è in rosso.
- **Titoli delle sezioni color rame**, per distinguere subito le categorie.

Riconoscimento dei giochi, interventi e misure non cambiano.

## 5.4.0

**Nome nuovo: PlayHush.** Quando giochi, il resto del PC fa silenzio.

**Quando giochi, si gioca e basta**
- **Chiude quello che non serve**, se lo accendi: i programmi con una finestra aperta escono e tornano dopo la partita. Mai a forza: chi scarica, lavora o ha qualcosa da salvare resta aperto finché non ha finito.
- **Niente finestre nere sopra il gioco:** quelle che compaiono mentre un programma si chiude vengono nascoste subito. Può restare un lampo.

**Ti dice com'è andata**
- **Cosa frenava:** scheda video, processore, memoria video o un limite di FPS, con un solo consiglio. Se i dati si contraddicono dice «forse» e propone una prova.
- **FPS veri e generati** separati, con PresentMon 2.4 o più recente e nei giochi che usano NVIDIA Reflex.
- **Prima e dopo:** scrivi cosa hai cambiato, rigiochi e confronta.
- **Misure più pulite:** scarta quelle fatte mentre si chiudono i programmi, che aggiungevano scatti non dovuti al gioco.
- **RAM quasi finita:** avvisa e dice chi ne usa di più.
- **Controller scollegato** durante la partita: lo trovi nel rapporto con l'orario.

**Progetto**
- Licenza MIT.
- Da questa versione il file lo crea GitHub dal codice pubblico, e si può verificare: [come si fa](https://github.com/Matt92Gd/playhush#-installazione-rapida).

**Se hai una versione precedente:** il programma ha cambiato nome. Prima di aprire PlayHush, nella vecchia versione spegni **Avvia con Windows**, poi clic destro sull'icona vicino all'orologio → **Esci**. Le impostazioni ripartono da zero.

**Da sapere:** chiudere i programmi libera memoria e toglie disturbi, ma a PC già libero gli FPS non cambiano. Le misure vengono da un solo PC.
