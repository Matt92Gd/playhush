# PlayHush: ciclo principale. Lo esegue PlayHush.exe dopo motore.ps1, passando:
#   $Ponte = collegamento con la finestra, $Dati = cartella dei dati, $Prova = nome di un finto gioco (solo per le prove)
$ErrorActionPreference = 'Continue'
$FileConfig  = "$Dati\config.json"
$FileLog     = "$Dati\game-watch.log"
$FilePartite = "$Dati\partite.csv"
$FileStato   = "$Dati\in-gioco.flag"      # esiste = si sta giocando
$FileMemorie = "$Dati\memoria-giochi.json"
$FileNvidia  = "$Dati\nvidia-prima.json"     # valori NVIDIA da rimettere con «Torna a prima»
$script:gioco = $null; $script:sopra = 0; $script:chiusoAlle = $null; $script:Pausa = $false; $script:pausaFino = $null; $script:Esci = $false; $script:Spegnimento = $false; $script:Guasto = ''; $script:attento = $script:contato = [datetime]::MinValue

# ---------- Dati per la finestra ----------

function Pubblica {
    $g = $script:gioco
    $Ponte.Stato = @{
        versione = $Versione; guasto = $script:Guasto; modo = "$($Cfg.modo)"; presentMon = [bool]$script:PresentMon
        fase = $(if ($script:Guasto) { 'errore' } elseif ($g) { 'gioco' } elseif ($script:Pausa) { 'pausa' } elseif ($script:chiusoAlle) { 'attesa' } else { 'pronto' })
        titolo = $(if ($g) { $g.Titolo }); nome = $(if ($g) { $g.Nome }); inizio = $(if ($g) { $g.Inizio.ToString('s') }); modoPartita = $(if ($g) { $g.Modo })
        fps = $(if ($g -and $g.Ultima) { $g.Ultima.Fps }); low1 = $(if ($g -and $g.Ultima) { $g.Ultima.Low1 })
        fatto = $script:Fatto; pausaFino = $(if ($script:Pausa -and $script:pausaFino) { $script:pausaFino.ToString('HH:mm') })
    } | ConvertTo-Json -Depth 5 -Compress
}
function Pubblica-Config {
    $piani = @(Comando 'powercfg' '/list' | ForEach-Object { if ($_ -match '([0-9a-f]{8}-[0-9a-f-]{27})\s+\((.+)\)') { @{ id = $Matches[1]; nome = $Matches[2] } } })
    $Ponte.Config = @{ cfg = $Cfg; protetti = $ProteggiBase; piani = $piani; cartelle = @($script:Cartelle) } | ConvertTo-Json -Depth 6 -Compress
}
function Pubblica-Partite {
    $r = @(if (Test-Path -LiteralPath $FilePartite) { Import-Csv -LiteralPath $FilePartite -Delimiter ';' -Encoding UTF8 })
    # Il consiglio sul limite vale per l'ultima partita di ogni gioco. Si prepara solo se c'è qualcosa da guardare e mai mentre si gioca: lì non si legge il driver
    $ultima = @{}; for ($i = 0; $i -lt $r.Count; $i++) { $ultima[$r[$i].Gioco] = $i }
    $misurate = @($r | Where-Object { $_.FpsBassi }).Count; $gsync = if ($misurate -and -not $script:gioco) { Modo-Gsync (Leggi-Nvidia) } else { 0 }; $hz = if ($gsync) { Hz-Schermo } else { 0 }
    # Le spiegazioni si preparano qui una volta sola, a partita finita
    for ($i = [math]::Max(0, $r.Count - 200); $i -lt $r.Count; $i++) {
        $f = Spiega-Freno $r[$i]; $dopo = Prima-Dopo $r $i; $limite = if ($gsync -and $ultima[$r[$i].Gioco] -eq $i) { Consiglio-Limite $r $i $gsync $hz }
        $r[$i] | Add-Member -NotePropertyMembers @{ FrenoNome = $f.Nome; FrenoTesto = $f.Testo; Dettaglio = @(Righe-Partita $r[$i]; if ($limite) { $limite }) -join "`n"; PrimaDopo = "$dopo" } -Force
    }
    $Ponte.Partite = @{ confronto = @(Confronta-Partite $r); righe = @($r | Select-Object -Last 200) } | ConvertTo-Json -Depth 4 -Compress
}

function Carica-Config {
    $script:Cfg = Leggi-Config $FileConfig
    [PlayHush.Lingua]::Scegli($Cfg.lingua)
    $script:Cartelle = Trova-CartelleGiochi; $script:NonGioco = @{}
    Avvia-Vedetta   # se si sta giocando riparte con i valori nuovi
}

# ---------- Partita ----------

# Solo quando si può intervenire: in «osserva», o col freno spento, non serve
function Ferma-Vedetta { if ($script:Vedetta) { $script:Vedetta.Ferma(); $script:Vedetta = $null } }
function Avvia-Vedetta {
    Ferma-Vedetta; $g = $script:gioco; $b = $Cfg.bilanciamento
    if ($g -and $g.Modo -eq 'attiva' -and $b.attivo) { $script:Vedetta = $Ponte.Osserva($g.Id, $b.cpuTotaleMinima, $b.coreMinimi, $b.letture); foreach ($n in $g.Frenati.Keys) { $script:Vedetta.Ignora($n) } }
}
function Inizia($trovato, $descr) {
    $script:chiusoAlle = $null
    $script:gioco = Nuova-Partita $trovato
    $script:Fatto = @{}; Pubblica
    Entra-In-Gioco $script:gioco $descr
    Avvia-Vedetta
}
function Termina {
    Ferma-Vedetta
    $finito = $script:gioco; $script:gioco = $null; $script:sopra = 0; Annota-Nere
    Finisci-Partita $finito; Pubblica-Partite
}

function Metti-Pausa([bool]$si, [int]$minuti = 0) {
    $script:Pausa = $si; $script:pausaFino = if ($si -and $minuti -gt 0) { (Get-Date).AddMinutes($minuti) }
    Scrivi $(if (-not $si) { 'Pausa finita' } elseif ($script:pausaFino) { "Messa in pausa fino alle $($script:pausaFino.ToString('HH:mm'))" } else { 'Messa in pausa' })
}
function Un-Giro {
    if ($script:pausaFino -and (Get-Date) -ge $script:pausaFino) { Metti-Pausa $false }
    $g = $script:gioco
    if ($g) {
        # Solo ID e nome, presi dall'elenco di Windows: il gioco non viene aperto
        $vivo = Get-Process -Id $g.Id -ErrorAction SilentlyContinue
        if (-not $vivo -or $vivo.ProcessName -ne $g.Nome) {
            Scrivi 'Gioco chiuso'; $script:chiusoAlle = Get-Date; Termina
        } else {
            Misura-Fotogrammi $g; Annota-Nere
            if ($g.Modo -eq 'attiva') { Bilancia $g; if ($script:InAttesa) { Riprova-Chiusure $g } }
            if (((Get-Date) - $g.UltimoControllo).TotalSeconds -ge 60) {
                $uso = Uso-3D
                Controllo-Minuto $g $uso
                $altro = if ($uso[$g.Id] -lt 10) { Cerca-Gioco $uso }
                if ($altro -and $altro.Id -ne $g.Id) {
                    # Era la finestra di avvio: il gioco vero è un altro programma
                    Scrivi "Passo da $($g.Nome) a $($altro.Nome)"
                    Termina; Inizia $altro "$($altro.Nome) ($($altro.Uso)%)"
                } elseif (((Get-Date) - $g.UltimoUso).TotalMinutes -ge $Cfg.minutiFermo) {
                    Scrivi "Gioco aperto ma fermo da $($Cfg.minutiFermo) minuti"; Termina
                }
            }
        }
    } elseif (-not $script:Pausa) {
        try { Controlla-Scritture } catch { Scrivi "  scritture NVIDIA non lette: $($_.Exception.Message)" }
        # Un gioco che carica usa la scheda video a tratti, anche per pochi secondi: appena parte si guarda ogni secondo, per due minuti
        if (Sta-Partendo) { $script:attento = (Get-Date).AddMinutes(2) }
        $trovato = Cerca-Gioco (Uso-3D)
        # I programmi sconosciuti si contano sempre al ritmo normale: le letture ravvicinate valgono solo per le cartelle di giochi
        if (((Get-Date) - $script:contato).TotalSeconds -ge $Cfg.intervalloSecondi - 0.5) { $script:contato = Get-Date; if ($trovato) { $script:sopra++ } else { $script:sopra = 0 } }
        if ($trovato -and ($trovato.Noto -or $script:sopra -ge $Cfg.letturePerEntrare)) {
            try { Carica-Config } catch { Avvisa "$($_.Exception.Message). Uso la configurazione di prima." }
            Inizia $trovato "$($trovato.Nome) ($($trovato.Uso)%$(if ($trovato.Noto) { ', cartella di giochi' }))"
        }
    }
    # Fuori dal gioco ma con il file ancora lì: c'è un ripristino da fare (o da riprovare)
    if (-not $script:gioco -and $script:sopra -eq 0 -and (-not $script:chiusoAlle -or ((Get-Date) - $script:chiusoAlle).TotalSeconds -ge $Cfg.attesaRipristino)) {
        $script:chiusoAlle = $null
        if (Test-Path -LiteralPath $FileStato) { $null = Ripristina }
    }
    Pubblica
}

# ---------- Ordini dalla finestra ----------

# Dopo un cambio al bilanciamento, a partita in corso
function Libera-Protetti([bool]$anchePriorita) {
    if (-not (Test-Path -LiteralPath $FileStato)) { return }
    # Chi aveva i core limitati li riprende subito se il limite viene spento o se il programma viene protetto
    if (-not $Cfg.bilanciamento.attivo -or -not $Cfg.bilanciamento.limitaCore) { Rimetti-Core } else { Rimetti-Core { (Protetto $_.nome) -or (Protetto $_.capo) } }
    # Un programma appena protetto torna subito come prima, senza aspettare la fine della partita
    if ($anchePriorita) { $ids = @((Leggi-Stato).priorita | Where-Object { Protetto $_.nome } | ForEach-Object { $_.id }); if ($ids) { Rimetti-Priorita $ids } }
}
function Cambia-Voce($voce, $valore) {
    Scrivi-Voce $FileConfig $voce $valore
    Carica-Config
    Scrivi "Impostazione cambiata: $voce"
    if ($voce -like 'bilanciamento.*') { Libera-Protetti ($voce -eq 'bilanciamento.proteggi') }
    Pubblica-Config
}
# La scelta fatta nella pagina Programmi: 0 = dopo il gioco come gli altri, 1 = lasciarlo stare, 2 = chiuderlo e riaprirlo.
# La finestra manda solo il nome e la scelta. I due elenchi si cambiano qui, un ordine alla volta, partendo dalla configurazione
# sul disco e in una scrittura sola: così due scelte veloci non si cancellano a vicenda.
function Scegli-Programma($nome, [int]$scelta) {
    if (-not "$nome" -or $scelta -notin 0, 1, 2) { throw 'scelta non valida' }
    Carica-Config
    Scrivi-Voci $FileConfig @{
        'bilanciamento.proteggi' = @(@($Cfg.bilanciamento.proteggi | Where-Object { $_ -ne $nome }) + @(if ($scelta -eq 1) { $nome }))
        'chiudiProgrammi'        = @(@($Cfg.chiudiProgrammi | Where-Object { $_ -ne $nome }) + @(if ($scelta -eq 2) { $nome }))
    }
    Carica-Config
    Scrivi "Impostazione cambiata: $nome"
    Libera-Protetti $true
    Pubblica-Config
}
# Controllo PC legge driver, nvidia-smi e registro eventi: in partita non parte, anche se l'ordine arriva lo stesso (la finestra spegne
# già il pulsante). E la finestra riceve sempre una risposta, anche se il controllo dà errore: altrimenti resterebbe ferma su «Controllo…»
function Esegui-Controlli {
    $r = { param($testo) [pscustomobject]@{ Nome = 'Controllo PC'; Esito = 'info'; Testo = $testo; Apri = ''; Obiettivo = '' } }
    if ($script:gioco) { return & $r 'In partita il controllo non parte, per non disturbare il gioco. Riprova a partita finita.' }
    try { Controlli-PC } catch { Scrivi "Controllo PC non riuscito: $($_.Exception.Message)"; & $r "Il controllo non è riuscito: $($_.Exception.Message)" }
}
function Esegui-Ordine($o) {
    switch ($o.Azione) {
        'voce'      { Cambia-Voce $o.Voce $o.Valore }
        'programma' { Scegli-Programma $o.Voce ([int]$o.Valore) }
        'rileggi'   { Carica-Config; $script:Guasto = ''; Pubblica-Config }
        'nota'      { Scrivi-Nota $o.Voce $o.Valore; Scrivi 'Nota della partita salvata'; Pubblica-Partite }
        'controlli' { $Ponte.Controlli = ConvertTo-Json @(Esegui-Controlli) -Depth 3 -Compress }
        'nvidia'    {
            $esito = 'ok'; $testo = try { Cambia-Nvidia $o.Voce $o.Valore } catch { $esito = 'attenzione'; Scrivi "NVIDIA: $($_.Exception.Message)"; $_.Exception.Message }
            $Ponte.Controlli = ConvertTo-Json (@(Esegui-Controlli) + [pscustomobject]@{ Nome = ''; Esito = $esito; Testo = "$testo"; Apri = ''; Obiettivo = 'esito' }) -Depth 3 -Compress
        }
        'pausa'     {
            Metti-Pausa ([bool]$o.Valore) ([int]$o.Voce)
            if ($script:Pausa) { if ($script:gioco) { Termina }; $script:chiusoAlle = $null; if (Test-Path -LiteralPath $FileStato) { $null = Ripristina } }
        }
        'nonGioco'  {
            if (-not $script:gioco) { return }
            $nome = $script:gioco.Nome; Scrivi "$nome non è un gioco: non lo tratterò più come tale"
            Termina; $script:chiusoAlle = $null
            Cambia-Voce 'escludi' @(@($Cfg.escludi) + $nome | Select-Object -Unique)
            if (Test-Path -LiteralPath $FileStato) { $null = Ripristina }
        }
        'disturbo'  {   # dalla vedetta. Un avviso rimasto in coda da una partita finita non vale più
            $g = $script:gioco
            if ($g -and $script:Vedetta -and $o.Valore.Gioco -eq $g.Id) { try { Bilancia $g $o.Valore } catch { Scrivi "errore: $($_.Exception.Message) (riga $($_.InvocationInfo.ScriptLineNumber))" } }
        }
        'vedetta'   { Ferma-Vedetta; Scrivi "Vedetta ferma ($($o.Voce)): chi disturba si controlla ogni $($Cfg.intervalloSecondi) secondi" }
        'esci'      { $script:Esci = $true }
        'spegnimento' { $script:Spegnimento = $true; $script:Esci = $true }
    }
    Pubblica
}

# ---------- Avvio e ciclo ----------

$script:Cfg = Config-Base
if (-not (Test-Path -LiteralPath $FileConfig)) { Scrivi-Voce $FileConfig 'guidaVista' $false }   # primo avvio
try { Carica-Config } catch { $script:Guasto = $_.Exception.Message; Scrivi "Configurazione da correggere: $($script:Guasto)" }
$script:PresentMon = Trova-PresentMon
if ((Test-Path -LiteralPath $FileLog) -and (Get-Item -LiteralPath $FileLog).Length -gt 1MB) { Move-Item -LiteralPath $FileLog "$FileLog.vecchio" -Force }
Get-ChildItem "$Dati\fotogrammi-*.csv" -ErrorAction SilentlyContinue | Remove-Item -ErrorAction SilentlyContinue   # campioni rimasti da uno spegnimento
Scrivi "Avvio v$Versione, modo $($Cfg.modo), PresentMon $(if ($script:PresentMon) { 'trovato' } else { 'non trovato' })$(if ($Prova) { " - PROVA con $Prova" })"
Pubblica; Pubblica-Config; Pubblica-Partite

while (-not $script:Esci) {
    # Con la configurazione sbagliata non si interviene su niente: si aspetta che venga corretta
    if (-not $script:Guasto) { try { Un-Giro } catch { Scrivi "errore: $($_.Exception.Message) (riga $($_.InvocationInfo.ScriptLineNumber))" } }
    $fine = (Get-Date).AddSeconds($(if (-not $script:gioco -and -not $script:Pausa -and (Get-Date) -lt $script:attento) { [math]::Min(1, $Cfg.intervalloSecondi) } else { $Cfg.intervalloSecondi }))
    while (-not $script:Esci -and ($manca = [int]($fine - (Get-Date)).TotalMilliseconds) -gt 0) {
        $o = $Ponte.Attendi($manca); if (-not $o) { break }
        try { Esegui-Ordine $o } catch { Avvisa "$($o.Azione) $($o.Voce): $($_.Exception.Message)"; Pubblica-Config }
    }
}

if ($script:Spegnimento) {
    # Windows si spegne: si salva la partita e niente altro. Programmi chiusi, Docker e piano energetico restano in in-gioco.flag
    # e tornano a posto al prossimo avvio, come dopo una mancanza di corrente
    if ($script:gioco) { Ferma-Vedetta; try { Finisci-Partita $script:gioco $true } catch { Scrivi "  partita non salvata: $($_.Exception.Message)" }; $script:gioco = $null }
    if (Test-Path -LiteralPath $FileStato) { Scrivi 'Windows si spegne: rimetto a posto al prossimo avvio' }
} else {
    if ($script:gioco) { Termina }
    if (Test-Path -LiteralPath $FileStato) { $null = Ripristina }
}
Scrivi 'Programma chiuso'
