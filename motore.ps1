# PlayHush: funzioni. Questo file non fa niente da solo: lo caricano il programma (con ciclo.ps1) e prove.ps1.
# Regola fissa: il processo del gioco non viene MAI aperto né modificato. ID, nome, percorso e tempi si leggono da Windows (WMI).

$Versione = '6.1.0'

# ---------- Configurazione ----------

function Config-Base {
    @{
        lingua             = ''           # it | en | vuoto = quella di Windows
        guidaVista         = $true        # false = all'apertura mostra la guida iniziale
        modo               = 'attiva'     # attiva | osserva (misura e basta) | alterna (una partita sì e una no, per confrontare)
        intervalloSecondi  = 10
        sogliaSconosciuti  = 35           # % di uso 3D perché un programma sconosciuto conti come gioco
        sogliaNoti         = 10           # % che basta se il programma sta in una cartella di giochi
        letturePerEntrare  = 3
        minutiFermo        = 10
        attesaRipristino   = 60           # secondi dopo la chiusura, nel caso il gioco venga riavviato
        notificaFine       = $true
        obiettivo          = 'equilibrato'   # fps | equilibrato | qualita: quali consigli NVIDIA mostrare in Controllo PC
        cartelleGiochi     = @()          # in più rispetto a Steam, Epic e Xbox, trovate da sole
        nonGiochi          = @('*\wallpaper_engine\*', '*\SteamVR\*', '*\Lossless Scaling\*', '*launcher*.exe')
        escludi            = @()          # nomi di programmi da non trattare mai come giochi
        titoli             = @()          # nomi leggibili, per esempio "emulatore=Nome del gioco"
        ollama             = @{ indirizzo = 'http://127.0.0.1:11434' }
        comfyui            = @{ porta = 8188; azione = 'libera'; percorso = '' }   # libera | chiudi | niente
        contenitoriDocker  = @()          # contenitori da fermare e poi riaccendere
        memoriaVideo       = @{ impara = $true; margineGB = 1; giochi = @{} }      # giochi: nome programma -> GB che gli servono
        rallentaSempre     = @('ollama', 'com.docker.backend')
        sfondo             = @{ attivo = $true }      # durante il gioco tutti i programmi in background passano dopo il gioco
        chiudiProgrammi    = @()          # programmi da chiudere mentre giochi e riaprire dopo
        chiudiAltri        = $false       # chiude e poi riapre anche ogni altro programma con una finestra, compresi quelli installati in futuro
        pianoEnergia       = ''           # vuoto = non toccarlo | GUID del piano da usare mentre giochi
        alleggerisciRam    = @()          # programmi di cui spostare su disco la RAM ferma (restano aperti)
        alleggerisciComandi = @()         # come sopra, ma riconosciuti dalla riga di comando
        bilanciamento      = @{ attivo = $true; cpuTotaleMinima = 50; coreMinimi = 0.5; letture = 2; limitaCore = $true; coreConcessi = 2; proteggi = @() }   # chi esagera resta su pochi core finché giochi
        potenza            = @{ controlla = $true; minimoWatt = 0; attivitaAfterburner = ''; profiloAfterburner = 0 }   # 0 = 95% del valore di fabbrica
        fotogrammi         = @{ presentMon = ''; durataSecondi = 60; ogniSecondi = 300 }
    }
}

# Unisce i valori scelti dall'utente a quelli di base. Una voce sconosciuta o del tipo sbagliato ferma l'avvio con un messaggio chiaro.
function Unisci-Config($base, $scelte, $dove = '') {
    foreach ($v in $scelte.PSObject.Properties) {
        $nome = $v.Name
        if ($nome -like '_*') { continue }   # commenti
        if (-not $base.ContainsKey($nome)) { throw "config.json: voce sconosciuta '$dove$nome'" }
        if ($base[$nome] -is [hashtable]) {
            if ($v.Value -isnot [Management.Automation.PSCustomObject]) { throw "config.json: '$dove$nome' deve essere un blocco { }" }
            if ($nome -eq 'giochi') { foreach ($g in $v.Value.PSObject.Properties) { if ($g.Name -notlike '_*') { $base[$nome][$g.Name] = [double]$g.Value } } }
            else { Unisci-Config $base[$nome] $v.Value "$dove$nome." }
        }
        elseif ($base[$nome] -is [array]) { $base[$nome] = @($v.Value | ForEach-Object { "$_" }) }
        elseif ($base[$nome] -is [bool]) { if ($v.Value -isnot [bool]) { throw "config.json: '$dove$nome' deve essere true o false" }; $base[$nome] = $v.Value }
        elseif ($base[$nome] -is [string]) { $base[$nome] = "$($v.Value)" }
        else {
            if ($v.Value -is [string] -or $v.Value -is [bool] -or $null -eq $v.Value) { throw "config.json: '$dove$nome' deve essere un numero" }
            $base[$nome] = [double]$v.Value
        }
    }
}

function Leggi-Config($file) {
    $c = Config-Base
    if (Test-Path -LiteralPath $file) { Unisci-Config $c (Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json) }
    if ($c.modo -notin 'attiva', 'osserva', 'alterna') { throw "config.json: 'modo' deve essere attiva, osserva o alterna" }
    if ($c.lingua -notin '', 'it', 'en') { throw "config.json: 'lingua' deve essere it, en o vuota" }
    if ($c.comfyui.azione -notin 'libera', 'chiudi', 'niente') { throw "config.json: 'comfyui.azione' deve essere libera, chiudi o niente" }
    if ($c.pianoEnergia -and $c.pianoEnergia -notmatch '^[0-9a-fA-F-]{36}$') { throw "config.json: 'pianoEnergia' deve essere il codice di un piano (powercfg /list)" }
    if ($c.obiettivo -notin 'fps', 'equilibrato', 'qualita') { throw "config.json: 'obiettivo' deve essere fps, equilibrato o qualita" }
    if ($c.bilanciamento.coreConcessi -lt 1) { throw "config.json: 'bilanciamento.coreConcessi' deve essere almeno 1" }
    if ($c.intervalloSecondi -lt 1) { throw "config.json: 'intervalloSecondi' deve essere almeno 1" }
    return $c
}

# Cambia una sola voce (per esempio 'bilanciamento.attivo') e controlla il risultato prima di salvarlo
function Scrivi-Voce($file, $voce, $valore) {
    $j = if (Test-Path -LiteralPath $file) { Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json } else { [pscustomobject]@{} }
    $o = $j; $parti = $voce.Split('.')
    foreach ($p in $parti | Select-Object -SkipLast 1) {
        if (-not $o.PSObject.Properties[$p]) { $o | Add-Member -NotePropertyName $p -NotePropertyValue ([pscustomobject]@{}) }
        $o = $o.$p
    }
    $o | Add-Member -NotePropertyName $parti[-1] -NotePropertyValue $valore -Force
    # PowerShell 5.1 scrive & ' < > come \u0026...: si rimettono leggibili, senza toccare le barre doppie dei percorsi
    $testo = [regex]::Replace(($j | ConvertTo-Json -Depth 6), '(?<!\\)((?:\\\\)*)\\u00(26|27|3c|3e)', { param($m) $m.Groups[1].Value + [char][Convert]::ToInt32($m.Groups[2].Value, 16) })
    [IO.File]::WriteAllText("$file.nuovo", $testo, (New-Object Text.UTF8Encoding $false))
    try { [void](Leggi-Config "$file.nuovo"); Move-Item -LiteralPath "$file.nuovo" $file -Force } finally { Remove-Item -LiteralPath "$file.nuovo" -ErrorAction SilentlyContinue }
}

# ---------- Registro e avvisi ----------

function Pubblica { }   # il programma la sostituisce con quella che aggiorna la finestra

# Avvia un comando senza mai aprire una finestra nera sopra il gioco. $Codice = codice di uscita (-1 se non è partito)
function Comando($file, $argomenti, $secondi = 30) {
    $script:Codice = -1
    $i = New-Object Diagnostics.ProcessStartInfo $file, $argomenti
    $i.UseShellExecute = $false; $i.CreateNoWindow = $true; $i.RedirectStandardOutput = $true; $i.RedirectStandardError = $true
    $i.StandardOutputEncoding = [Text.Encoding]::GetEncoding([cultureinfo]::CurrentCulture.TextInfo.OEMCodePage)
    try { $p = [Diagnostics.Process]::Start($i) } catch { return }
    $testo = $p.StandardOutput.ReadToEndAsync(); $null = $p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit($secondi * 1000)) { try { $p.Kill() } catch { }; return }
    $script:Codice = $p.ExitCode
    $testo.Result -split "`r?`n" | Where-Object { $_ }
}

function Traduci($t) { if ('PlayHush.Lingua' -as [type]) { [PlayHush.Lingua]::T("$t") } else { "$t" } }
# Se il registro è occupato da un altro programma (un antivirus, un editor) si riprova per un attimo, invece di perdere la riga
function Scrivi($msg) {
    $riga = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $(Traduci $msg)"
    for ($i = 0; $i -lt 10; $i++) { try { Add-Content -LiteralPath $FileLog -Value $riga -Encoding UTF8 -ErrorAction Stop; return } catch { Start-Sleep -Milliseconds 30 } }
    Add-Content -LiteralPath $FileLog -Value $riga -Encoding UTF8
}

function Notifica($testo, $tipo = 'Info') { if ($Ponte) { $Ponte.Notifica($testo, $tipo) } }
# Riassunto di cosa è stato fatto, mostrato nella finestra
$script:Fatto = @{}
function Segna($voce, $testo, $esito = 'ok') { $script:Fatto[$voce] = @{ Testo = $testo; Esito = $esito } }
function Avvisa($testo) { Scrivi "  AVVISO: $testo"; Notifica $testo 'Warning' }

# ---------- Riconoscere il gioco ----------

$EscludiBase = 'ollama', 'llama-server', 'lm studio', 'python', 'pythonw', 'chromium', 'chrome', 'msedge', 'msedgewebview2', 'brave', 'firefox', 'opera', 'vivaldi',
    'claude', 'antigravity', 'code', 'cursor', 'discord', 'steam', 'steamwebhelper', 'epicgameslauncher', 'galaxyclient', 'playnite.desktopapp', 'playnite.fullscreenapp',
    'wallpaper32', 'wallpaper64', 'obs64', 'vlc', 'mpv', 'blender', 'resolve', 'capcut', 'photoshop', 'docker desktop', 'com.docker.backend',
    'dwm', 'explorer', 'csrss', 'system', 'shellexperiencehost', 'shellhost', 'searchhost', 'startmenuexperiencehost', 'textinputhost', 'applicationframehost',
    'svchost', 'powershell', 'pwsh', 'windowsterminal', 'nvidia overlay', 'nvcontainer', 'radeonsoftware', 'streamdeck', 'msiafterburner', 'rtss'

function Trova-CartelleGiochi {
    $trovate = @('?:\XboxGames\*', '*\steamapps\common\*')
    foreach ($m in Get-ChildItem "$env:ProgramData\Epic\EpicGamesLauncher\Data\Manifests\*.item" -ErrorAction SilentlyContinue) {
        try { $dove = (Get-Content -LiteralPath $m.FullName -Raw -Encoding UTF8 | ConvertFrom-Json).InstallLocation; if ($dove) { $trovate += ($dove -replace '/', '\').TrimEnd('\') + '\*' } } catch { }
    }
    @($trovate + $Cfg.cartelleGiochi | Select-Object -Unique)
}

function Percorso-Gioco($percorso) {
    if (-not $percorso) { return $false }
    foreach ($n in $Cfg.nonGiochi) { if ($percorso -like $n) { return $false } }
    foreach ($c in $script:Cartelle) { if ($percorso -like $c) { return $true } }
    return $false
}

# Nome leggibile: la cartella del gioco, se si riconosce, altrimenti il nome del programma
function Titolo-Gioco($percorso, $nome) {
    foreach ($t in $Cfg.titoli) { $a, $b = "$t".Split('=', 2); if ($b -and $a.Trim() -eq $nome) { return $b.Trim() } }
    if ($percorso -match '\\steamapps\\common\\([^\\]+)\\' -or $percorso -match '\\XboxGames\\([^\\]+)\\' -or $percorso -match '\\Epic Games\\([^\\]+)\\') { return $Matches[1].Trim() }
    return $nome
}

# Uso 3D della scheda video per programma: @{ pid = percento }
function Uso-3D {
    $uso = @{}
    if ($Prova) { foreach ($p in Get-Process -Name $Prova -ErrorAction SilentlyContinue) { $uso[$p.Id] = 100 }; return $uso }
    foreach ($c in (Get-Counter '\GPU Engine(*engtype_3D)\Utilization Percentage' -ErrorAction SilentlyContinue).CounterSamples) {
        # Status diverso da 0 = campione non valido (programma appena chiuso): si salta solo quello
        if ($c.Status -eq 0 -and $c.InstanceName -match 'pid_(\d+)_') { $uso[[int]$Matches[1]] += $c.CookedValue }
    }
    return $uso
}

# Il programma più pesante che sembra un gioco, o niente. Noto = sta in una cartella di giochi.
function Cerca-Gioco($uso) {
    foreach ($id in ($uso.Keys | Sort-Object { $uso[$_] } -Descending)) {
        if ($uso[$id] -lt $Cfg.sogliaNoti) { break }
        $p = Get-CimInstance Win32_Process -Filter "ProcessId=$id" -Property ProcessId, Name, ExecutablePath -ErrorAction SilentlyContinue
        if (-not $p) { continue }
        $nome = $p.Name -replace '\.exe$', ''
        if ($EscludiBase -contains $nome -or $Cfg.escludi -contains $nome) { continue }
        $noto = Percorso-Gioco $p.ExecutablePath
        if ($noto -or $uso[$id] -ge $Cfg.sogliaSconosciuti) { return [pscustomobject]@{ Id = [int]$id; Nome = $nome; Noto = $noto; Percorso = $p.ExecutablePath; Uso = [math]::Round($uso[$id]) } }
    }
}

# ---------- Stato della scheda video ----------

# Dalla libreria del driver, con lo stesso calcolo della finestra. Niente se non risponde o se manca un valore che serve qui.
function Scheda-Nvml { if ('PlayHush.Schede' -as [type]) { $s = [PlayHush.Schede]::Leggi(); if ($s -and $s.Completa) { $s } } }
function Stato-Scheda {
    $n = Scheda-Nvml
    if ($n) { return [pscustomobject]@{ Watt = [math]::Round($n.Watt, 2); Limite = [math]::Round($n.Limite, 2); LimiteFabbrica = [math]::Round($n.LimiteFabbrica, 2); Gradi = $n.Gradi; UsataGB = [math]::Round($n.UsataGB, 2); TotaleGB = [math]::Round($n.TotaleGB, 2); Uso = $n.Uso; Nome = $n.Nome; Codice = $n.Codice; Bus = $n.Bus } }
    # Ripiego: nvidia-smi, scegliendo la scheda con la stessa regola
    $r = Comando 'nvidia-smi' '--query-gpu=power.draw,power.limit,power.default_limit,temperature.gpu,memory.used,memory.total,utilization.gpu,name,display_active,pci.device_id,pci.bus_id --format=csv,noheader,nounits'
    if ($Codice -ne 0 -or -not $r) { return $null }
    $i = 0
    $tutte = foreach ($riga in $r) {
        $c = @("$riga".Split(',') | ForEach-Object { $_.Trim() }); $i++
        try { $v = @($c[0..6] | ForEach-Object { [double]::Parse($_, [cultureinfo]::InvariantCulture) }) } catch { continue }
        [pscustomobject]@{ Watt = $v[0]; Limite = $v[1]; LimiteFabbrica = $v[2]; Gradi = $v[3]; UsataGB = [math]::Round($v[4] / 1024, 2); TotaleGB = [math]::Round($v[5] / 1024, 2); Uso = $v[6]; Nome = $c[7]; Codice = $c[9]; Bus = $c[10]; Schermo = $c[8] -eq 'Enabled'; Indice = $i }
    }
    $tutte | Sort-Object @{ Expression = 'Schermo'; Descending = $true }, @{ Expression = 'TotaleGB'; Descending = $true }, Indice | Select-Object -First 1
}

function Memoria-Video-Gioco($id) {
    $s = (Get-Counter "\GPU Process Memory(pid_${id}_*)\Dedicated Usage" -ErrorAction SilentlyContinue).CounterSamples
    if ($s) { [math]::Round(($s | Measure-Object CookedValue -Sum).Sum / 1GB, 2) } else { 0 }
}

function Watt-Minimi($s) { if ($Cfg.potenza.minimoWatt -gt 0) { $Cfg.potenza.minimoWatt } else { [math]::Round($s.LimiteFabbrica * 0.95) } }

# ---------- MSI Afterburner ----------

function Sezione-Ini($testo, $nome) {
    $h = @{}; $dentro = $false
    foreach ($r in $testo -split "`r?`n") {
        if ($r -match '^\[(.+)\]$') { $dentro = $Matches[1] -eq $nome; continue }
        if ($dentro -and $r -match '^([^=]+)=(.*)$') { $h[$Matches[1]] = $Matches[2] }
    }
    return $h
}

# La curva salvata: per ogni punto tensione (mV), frequenza di base (MHz) e scostamento (MHz)
function Scostamenti-Curva($hex) {
    if (-not $hex -or $hex.Length -lt 48) { return @() }
    $b = New-Object byte[] ($hex.Length / 2); for ($i = 0; $i -lt $b.Length; $i++) { $b[$i] = [Convert]::ToByte($hex.Substring($i * 2, 2), 16) }
    $n = [BitConverter]::ToInt32($b, 4)
    for ($i = 0; $i -lt $n -and 24 + $i * 12 -le $b.Length; $i++) { [double][math]::Round([BitConverter]::ToSingle($b, 20 + $i * 12)) }
}

# Quello che Afterburner sta applicando adesso (sola lettura della sua memoria condivisa)
function Leggi-Afterburner {
    try { $m = [IO.MemoryMappedFiles.MemoryMappedFile]::OpenExisting('MACMSharedMemory', 'Read') } catch { return $null }
    try {
        $v = $m.CreateViewAccessor(0, 0, 'Read')
        if ($v.ReadUInt32(0) -ne 0x4D41434D) { return $null }
        $testa = $v.ReadUInt32(8); $gpu = $v.ReadUInt32(12); $passo = $v.ReadUInt32(16)
        for ($g = 0; $g -lt $gpu; $g++) {
            $o = $testa + $g * $passo
            if ($v.ReadInt32($o + 46 * 4) -eq 0) { continue }   # scheda senza controllo di potenza (per esempio quella integrata)
            $curva = @(); $n = if ($passo -ge 300) { $v.ReadInt32($o + 71 * 4) } else { 0 }
            if ($n -gt 0 -and $n -le 512) { $curva = @(for ($i = 0; $i -lt $n; $i++) { [double][math]::Round($v.ReadInt32($o + 72 * 4 + $i * 12 + 8) / 1000) }) }
            return [pscustomobject]@{ Potenza = $v.ReadInt32($o + 43 * 4); Core = $v.ReadInt32($o + 47 * 4) / 1000; Memoria = $v.ReadInt32($o + 51 * 4) / 1000; Curva = $curva }
        }
    } finally { $m.Dispose() }
}

# Elenco delle differenze tra profilo e valori applicati. Vuoto = profilo attivo.
function Differenze-Profilo($profilo, $vivo) {
    if ($profilo.PowerLimit -and [int]$profilo.PowerLimit -ne $vivo.Potenza) { "potenza $($vivo.Potenza)% invece di $($profilo.PowerLimit)%" }
    if ($profilo.MemClkBoost -and [math]::Abs($profilo.MemClkBoost / 1000 - $vivo.Memoria) -gt 1) { "memoria $($vivo.Memoria) invece di $($profilo.MemClkBoost / 1000) MHz" }
    $c = @(Scostamenti-Curva $profilo.VFCurve)
    if ($c.Count) {
        # I punti alti si spostano di un gradino (15 MHz) con la temperatura: si tollerano
        $fuori = if ($c.Count -ne $vivo.Curva.Count) { $c.Count } else { @(0..($c.Count - 1) | Where-Object { [math]::Abs($c[$_] - $vivo.Curva[$_]) -gt 31 }).Count }
        if ($fuori -gt $c.Count * 0.05) { "curva diversa in $fuori punti su $($c.Count)" }
    } elseif ($profilo.CoreClkBoost -and [math]::Abs($profilo.CoreClkBoost / 1000 - $vivo.Core) -gt 1) { "core $($vivo.Core) invece di $($profilo.CoreClkBoost / 1000) MHz" }
}

function Cartella-Afterburner {
    $att = $Cfg.potenza.attivitaAfterburner
    if ($att) { try { $f = (Get-ScheduledTask -TaskName $att -ErrorAction Stop).Actions[0].Execute; if ($f) { return Split-Path $f.Trim('"') } } catch { } }
    foreach ($d in "${env:ProgramFiles(x86)}\MSI Afterburner", "$env:ProgramFiles\MSI Afterburner") { if (Test-Path -LiteralPath $d) { return $d } }
}

# Attivo = $true / $false, oppure $null se non si può sapere
function Stato-Profilo($scheda) {
    $n = [int]$Cfg.potenza.profiloAfterburner
    $r = @{ Numero = $n; Attivo = $null; Avvio = $false; Testo = '' }
    if (-not $n) { $r.Testo = 'Nessun profilo scelto'; return $r }
    $vivo = Leggi-Afterburner
    if (-not $vivo) { $r.Attivo = $false; $r.Testo = 'MSI Afterburner è chiuso'; return $r }
    $dir = Cartella-Afterburner
    $id = if ($scheda.Codice) { $scheda.Codice } else { "$(@(Comando 'nvidia-smi' '--query-gpu=pci.device_id --format=csv,noheader')[0])".Trim() }   # 0x278310DE
    $filtro = if ($id -match '^0x(\w{4})(\w{4})$') { "VEN_$($Matches[2])&DEV_$($Matches[1])*.cfg" } else { 'VEN_*.cfg' }
    foreach ($f in $(if ($dir) { Get-ChildItem -LiteralPath "$dir\Profiles" -Filter $filtro -ErrorAction SilentlyContinue | Where-Object Extension -eq '.cfg' })) {
        $testo = [IO.File]::ReadAllText($f.FullName); $p = Sezione-Ini $testo "Profile$n"
        if (-not $p.PowerLimit) { continue }
        $avvio = Sezione-Ini $testo 'Startup'
        $r.Avvio = -not @('PowerLimit', 'CoreClkBoost', 'MemClkBoost', 'VFCurve' | Where-Object { "$($p[$_])" -ne "$($avvio[$_])" }).Count
        $diff = @(Differenze-Profilo $p $vivo)
        $r.Attivo = -not $diff.Count; $r.Testo = if ($diff.Count) { "Profilo $n non attivo: $($diff -join ', ')" } else { "Profilo $n attivo e verificato" }
        return $r
    }
    $r.Testo = "Il profilo $n non esiste per questa scheda"
    return $r
}

# Un profilo perso o un limite di potenza sceso per sbaglio tolgono prestazioni senza nessun errore.
# Riavviare l'attività pianificata di Afterburner riapplica le impostazioni di avvio senza chiedere permessi.
function Controlla-Potenza {
    if (-not $Cfg.potenza.controlla) { return }
    $s = Stato-Scheda; $p = Stato-Profilo $s
    $minimo = if ($s) { Watt-Minimi $s } else { 0 }
    $watt = if ($s) { ", limite $($s.Limite) W" }
    $bene = (-not $s -or $s.Limite -ge $minimo) -and $p.Attivo -ne $false
    if (-not $bene) {
        Scrivi "  Scheda video: $($p.Testo)$watt (minimo $minimo W)"
        $att = $Cfg.potenza.attivitaAfterburner
        if ($att -and ($p.Avvio -or -not $p.Numero -or $p.Testo -like '*chiuso*')) {
            try {
                Stop-ScheduledTask -TaskName $att -ErrorAction Stop; Start-Sleep -Seconds 2
                Start-ScheduledTask -TaskName $att -ErrorAction Stop; Start-Sleep -Seconds 8
                $s = Stato-Scheda; $p = Stato-Profilo $s; $watt = if ($s) { ", limite $($s.Limite) W" }
                $bene = (-not $s -or $s.Limite -ge $minimo) -and $p.Attivo -ne $false
                if ($bene) { Scrivi '  Afterburner riavviato: impostazioni riapplicate' }
            } catch { Scrivi "  Afterburner non riavviato: $($_.Exception.Message)" }
        }
    }
    $testo = "$(if ($p.Numero) { $p.Testo } else { 'Potenza controllata' })$watt"
    if ($bene) { Scrivi "  Scheda video: $testo"; Segna 'potenza' $testo }
    else { Segna 'potenza' $testo 'attenzione'; Avvisa "Scheda video: $testo. Applica il profilo giusto in MSI Afterburner." }
}

# ---------- Memoria video occupata dall'AI ----------

# Quali modelli togliere: tutti se non si sa quanto serve al gioco, altrimenti i più grandi finché il gioco ci sta
function Scegli-Modelli($modelli, $totaleGB, $usataDaAltriGB, $servonoGB, $margineGB) {
    if (-not $servonoGB -or -not $totaleGB) { return @($modelli) }
    $mancano = $servonoGB + $margineGB - ($totaleGB - $usataDaAltriGB)
    $via = @()
    foreach ($m in ($modelli | Sort-Object GB -Descending)) { if ($mancano -le 0) { break }; $via += $m; $mancano -= $m.GB }
    return $via
}

function Leggi-Memorie {
    $m = @{}
    if (Test-Path -LiteralPath $FileMemorie) { try { foreach ($p in (Get-Content -LiteralPath $FileMemorie -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties) { $m[$p.Name] = @($p.Value | ForEach-Object { [double]$_ }) } } catch { Scrivi "  memoria-giochi.json illeggibile: ricomincio" } }
    return $m
}

# Impara solo da partite vere, lunghe almeno 10 minuti e con tutta l'AI tolta: altrimenti il picco sarebbe falsato
function Impara-Memoria($g) {
    if (-not $Cfg.memoriaVideo.impara -or $g.Modo -ne 'attiva' -or $g.ModelliRimasti -or $g.PiccoGB -le 0 -or ((Get-Date) - $g.Inizio).TotalMinutes -lt 10) { return }
    $m = Leggi-Memorie
    $m[$g.Nome] = @(@($m[$g.Nome]) + $g.PiccoGB | Where-Object { $_ } | Select-Object -Last 5)
    $m | ConvertTo-Json | Set-Content -LiteralPath $FileMemorie -Encoding UTF8
}

function Serve-Al-Gioco($nome) {
    if ($Cfg.memoriaVideo.giochi.ContainsKey($nome)) { return $Cfg.memoriaVideo.giochi[$nome] }
    $visti = (Leggi-Memorie)[$nome]
    if ($Cfg.memoriaVideo.impara -and @($visti).Count -ge 2) { return ($visti | Measure-Object -Maximum).Maximum }
    return $null
}

function Svuota-Ollama($g) {
    $url = $Cfg.ollama.indirizzo
    if (-not $url) { return }
    try {
        $modelli = @((Invoke-RestMethod "$url/api/ps" -TimeoutSec 3).models | Where-Object { $_ } | ForEach-Object { [pscustomobject]@{ Nome = $_.name; GB = [math]::Round($_.size_vram / 1GB, 2) } })
        $script:OllamaMuto = $false
    } catch {
        if (-not $script:OllamaMuto) { Scrivi '  Ollama: spento, niente da liberare'; $script:OllamaMuto = $true }   # una riga sola per partita
        return
    }
    if (-not $modelli) { return }
    $s = Stato-Scheda
    $altri = if ($s) { $s.UsataGB - (Memoria-Video-Gioco $g.Id) } else { 0 }
    $via = @(Scegli-Modelli $modelli $(if ($s) { $s.TotaleGB }) $altri (Serve-Al-Gioco $g.Nome) $Cfg.memoriaVideo.margineGB)
    foreach ($m in $via) {
        try {
            Invoke-RestMethod "$url/api/generate" -Method Post -Body (@{ model = $m.Nome; keep_alive = 0 } | ConvertTo-Json) -ContentType 'application/json' -TimeoutSec 15 | Out-Null
            Scrivi "  Ollama: tolto $($m.Nome) ($($m.GB) GB di memoria video)"; $g.LiberatiGB += $m.GB; Segna 'video' "Liberati $([math]::Round($g.LiberatiGB, 1)) GB di memoria video dai modelli AI"
        } catch { Scrivi "  Ollama: $($m.Nome) non tolto: $($_.Exception.Message)" }
    }
    if ($via.Count -lt $modelli.Count) {
        if (-not $g.ModelliRimasti) { Scrivi "  Ollama: modelli lasciati in memoria perché il gioco ci sta lo stesso: $($modelli.Count - $via.Count)" }
        $g.ModelliRimasti = $true
    }
}

function Svuota-ComfyUI {
    if ($Cfg.comfyui.azione -eq 'niente') { return }
    $porta = [int]$Cfg.comfyui.porta
    $ascolta = Get-NetTCPConnection -LocalPort $porta -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $ascolta) { return }
    try {
        $coda = Invoke-RestMethod "http://127.0.0.1:$porta/queue" -TimeoutSec 3
        if (@($coda.queue_running | Where-Object { $_ }).Count + @($coda.queue_pending | Where-Object { $_ }).Count -gt 0) { Scrivi '  ComfyUI sta lavorando: lo lascio finire'; return }
        if ($Cfg.comfyui.azione -eq 'chiudi') {
            # Si chiude solo se è davvero ComfyUI: il percorso deve corrispondere a quello scritto nella configurazione
            $p = Get-Process -Id $ascolta.OwningProcess -ErrorAction Stop
            if ($Cfg.comfyui.percorso -and $p.Path -like $Cfg.comfyui.percorso) { Stop-Process -Id $p.Id -Force -ErrorAction Stop; Scrivi '  ComfyUI: chiuso'; if (-not $Fatto.video) { Segna 'video' 'ComfyUI chiuso' } }
            elseif (-not $script:ComfyLiberato) { Scrivi '  ComfyUI: NON chiuso, il percorso non corrisponde a comfyui.percorso'; $script:ComfyLiberato = $true }
        } elseif (-not $script:ComfyLiberato) {
            Invoke-RestMethod "http://127.0.0.1:$porta/free" -Method Post -Body '{"unload_models":true,"free_memory":true}' -ContentType 'application/json' -TimeoutSec 10 | Out-Null
            $script:ComfyLiberato = $true
            Scrivi '  ComfyUI: memoria video liberata'; if (-not $Fatto.video) { Segna 'video' 'Memoria video liberata da ComfyUI' }
        }
    } catch { Scrivi "  ComfyUI: $($_.Exception.Message)" }
}

# ---------- Stato su disco: serve a rimettere tutto a posto anche dopo un riavvio ----------

function Leggi-Stato {
    $s = @{ contenitori = @(); priorita = @(); core = @(); programmi = @(); piano = '' }
    if (Test-Path -LiteralPath $FileStato) {
        try { $j = Get-Content -LiteralPath $FileStato -Raw -Encoding UTF8 | ConvertFrom-Json; $s.contenitori = @($j.contenitori | Where-Object { $_ }); $s.priorita = @($j.priorita | Where-Object { $_ }); $s.core = @($j.core | Where-Object { $_ }); $s.programmi = @($j.programmi | Where-Object { $_ }); $s.piano = "$($j.piano)" }
        catch { Scrivi '  in-gioco.flag illeggibile: ripristino solo le priorità conosciute' }
    }
    return $s
}
function Salva-Stato($s) { @{ contenitori = @($s.contenitori); priorita = @($s.priorita); core = @($s.core | Where-Object { $_ }); programmi = @($s.programmi); piano = "$($s.piano)" } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $FileStato -Encoding UTF8 }

# Il ricordo si scrive PRIMA di fermare: se il PC si spegne in quel momento, al riavvio si sa cosa riaccendere
function Ferma-Contenitori {
    foreach ($c in $Cfg.contenitoriDocker) {
        if ($c -notmatch '^[\w.-]+$' -or "$(Comando 'docker' "inspect -f {{.State.Running}} $c")" -ne 'true') { continue }
        $s = Leggi-Stato
        if ($s.contenitori -notcontains $c) { $s.contenitori += $c; Salva-Stato $s }
        $null = Comando 'docker' "stop $c" 60
        if ($Codice -eq 0) { Scrivi "  Docker: fermato $c"; Segna 'docker' "Fermati: $($s.contenitori -join ', ')" } else { Scrivi "  Docker: $c NON fermato" }
    }
}

# ---------- Priorità ----------

# Abbassa la priorità di più programmi con una sola scrittura su disco, fatta prima di toccarli. Restituisce gli ID cambiati.
function Abbassa-Priorita($elenco, $classe) {
    $vivi = @{}; foreach ($p in Get-Process) { $vivi[$p.Id] = $p }
    $s = Leggi-Stato; $gia = @{}; foreach ($r in $s.priorita) { $gia["$($r.id)|$($r.avvio)"] = $true }
    $fare = @(); $nuove = @()
    foreach ($e in $elenco) {
        try {
            $p = $vivi[[int]$e.Id]
            if (-not $p -or $p.ProcessName -ne $e.Nome) { continue }
            $prima = "$($p.PriorityClass)"
            if ($prima -notin 'Normal', 'BelowNormal' -or $prima -eq $classe) { continue }   # chi ha una priorità speciale ce l'ha per un motivo
            $avvio = "$($p.StartTime.Ticks)"
            if (-not $gia["$($p.Id)|$avvio"]) { $nuove += [pscustomobject]@{ id = $p.Id; nome = $p.ProcessName; avvio = $avvio; prima = $prima; da = "$((Get-Date).Ticks)" } }
            $fare += $p
        } catch { }   # programmi di sistema o avviati da amministratore: si lasciano stare
    }
    if (-not $fare.Count) { return }
    if ($nuove.Count) { $s.priorita = @($s.priorita) + $nuove; Salva-Stato $s }
    foreach ($p in $fare) { try { $p.PriorityClass = $classe; $p.Id } catch { } }
}
function Cambia-Priorita($id, $nome, $classe) { return @(Abbassa-Priorita @([pscustomobject]@{ Id = $id; Nome = $nome }) $classe).Count -eq 1 }

# I programmi nati da uno rallentato nascono rallentati: si aggiungono al ricordo, così alla fine tornano normali anche loro
function Adotta-Figli($foto, $idGioco = -5) {
    $s = Leggi-Stato; if (-not $s.priorita.Count) { return }
    $noti = @{}; foreach ($r in $s.priorita) { $noti[[int]$r.id] = $r }
    $candidati = @(Scegli-Sfondo $foto $idGioco ([Diagnostics.Process]::GetCurrentProcess().SessionId) $true); $n = 0
    do {
        $altri = $false
        foreach ($c in $candidati) {
            $padre = $noti[$c.Padre]
            if (-not $padre -or -not $padre.da -or $noti[$c.Id] -or $padre.nome -eq $c.Nome) { continue }   # stesso nome = lo ha deciso il programma stesso
            try {
                $p = Get-Process -Id $c.Id -ErrorAction Stop; $avvio = $p.StartTime.Ticks
                if ("$($p.PriorityClass)" -notin 'BelowNormal', 'Idle' -or $avvio -lt [long]$padre.da) { continue }
                $noti[$c.Id] = [pscustomobject]@{ id = $c.Id; nome = $c.Nome; avvio = "$avvio"; prima = $padre.prima; da = "$avvio" }
                $s.priorita = @($s.priorita) + $noti[$c.Id]; $altri = $true; $n++
            } catch { }
        }
    } while ($altri)
    if ($n) { Salva-Stato $s }
}

function Rimetti-Priorita($soloIds = $null) {
    $s = Leggi-Stato; $restano = @()
    foreach ($r in $s.priorita) {
        if ($null -ne $soloIds -and $soloIds -notcontains $r.id) { $restano += $r; continue }
        try { $p = Get-Process -Id $r.id -ErrorAction Stop; if ($p.ProcessName -eq $r.nome -and "$($p.StartTime.Ticks)" -eq $r.avvio) { $p.PriorityClass = $r.prima } } catch { }
    }
    $s.priorita = $restano; Salva-Stato $s
}

# ---------- Limite di core ----------

# Gli ultimi core del processore, in forma di maschera (un bit per thread). 0 = nessun limite: processore piccolo o con più di 63 thread.
# Sui processori con core di due tipi gli ultimi sono quelli a basso consumo, e sugli X3D doppi quelli senza la cache in più.
function Maschera-Core($core, $thread, $concessi) {
    if ($core -lt 6 -or $thread -gt 63 -or $thread -lt $core -or $concessi -gt $core - 4) { return [long]0 }   # al gioco restano almeno 4 core
    $n = [int]$concessi * [int][math]::Floor($thread / $core)
    return [long](([math]::Pow(2, $n) - 1) * [math]::Pow(2, $thread - $n))
}
function Maschera-Limite {
    if (-not $Cfg.bilanciamento.limitaCore) { return [long]0 }
    if (-not $script:Core) { $script:Core = [int](Get-CimInstance Win32_Processor -Property NumberOfCores | Measure-Object NumberOfCores -Sum).Sum }
    return Maschera-Core $script:Core ([Environment]::ProcessorCount) ([int]$Cfg.bilanciamento.coreConcessi)
}

# Sposta i programmi indicati sugli ultimi core. Come per le priorità, il ricordo si scrive prima. Restituisce gli ID spostati.
function Limita-Core($elenco, $capo) {
    $limite = Maschera-Limite; if (-not $limite) { return }
    $tutti = [long]([math]::Pow(2, [Environment]::ProcessorCount) - 1); $fare = @(); $nuovi = @()
    foreach ($e in $elenco) {
        try {
            $p = Get-Process -Id $e.Id -ErrorAction Stop
            if ($p.ProcessName -ne $e.Nome -or [long]$p.ProcessorAffinity -ne $tutti) { continue }   # chi ha già dei core scelti li ha per un motivo
            $nuovi += [pscustomobject]@{ id = $p.Id; nome = $p.ProcessName; avvio = "$($p.StartTime.Ticks)"; prima = "$tutti"; limite = "$limite"; da = "$((Get-Date).Ticks)"; capo = $capo }
            $fare += $p
        } catch { }
    }
    if (-not $fare.Count) { return }
    $s = Leggi-Stato; $s.core = @($s.core) + $nuovi; Salva-Stato $s
    foreach ($p in $fare) { try { $p.ProcessorAffinity = [IntPtr]$limite; $p.Id } catch { } }
}

# Chi nasce da un programma limitato nasce limitato: si aggiunge al ricordo, così torna libero insieme a lui
function Adotta-Core($foto, $idGioco = -5) {
    $s = Leggi-Stato; if (-not $s.core.Count) { return }
    $noti = @{}; foreach ($r in $s.core) { $noti[[int]$r.id] = $r }
    $candidati = @(Scegli-Sfondo $foto $idGioco ([Diagnostics.Process]::GetCurrentProcess().SessionId) $true); $n = 0
    do {
        $altri = $false
        foreach ($c in $candidati) {
            $padre = $noti[$c.Padre]; if (-not $padre -or $noti[$c.Id]) { continue }
            try {
                $p = Get-Process -Id $c.Id -ErrorAction Stop; $avvio = $p.StartTime.Ticks
                if ("$([long]$p.ProcessorAffinity)" -ne $padre.limite -or $avvio -lt [long]$padre.da) { continue }
                $noti[$c.Id] = [pscustomobject]@{ id = $c.Id; nome = $c.Nome; avvio = "$avvio"; prima = $padre.prima; limite = $padre.limite; da = "$avvio"; capo = $padre.capo }
                $s.core = @($s.core) + $noti[$c.Id]; $altri = $true; $n++
            } catch { }
        }
    } while ($altri)
    if ($n) { Salva-Stato $s }
}

# Ridà tutti i core a chi corrisponde al filtro (senza filtro: a tutti)
function Rimetti-Core([scriptblock]$filtro = { $true }) {
    $s = Leggi-Stato; if (-not $s.core.Count) { return }
    $via = @($s.core | Where-Object $filtro); if (-not $via.Count) { return }
    foreach ($r in $via) {
        try { $p = Get-Process -Id $r.id -ErrorAction Stop; if ($p.ProcessName -eq $r.nome -and "$($p.StartTime.Ticks)" -eq $r.avvio -and "$([long]$p.ProcessorAffinity)" -eq $r.limite) { $p.ProcessorAffinity = [IntPtr][long]$r.prima } } catch { }
    }
    $s.core = @($s.core | Where-Object { $via -notcontains $_ }); Salva-Stato $s
}

# Fotografia dei processi letta da WMI: nessun processo viene aperto
function Foto-Processi {
    $f = @{}
    foreach ($p in Get-CimInstance -Query 'SELECT ProcessId,ParentProcessId,SessionId,Name,ExecutablePath,KernelModeTime,UserModeTime FROM Win32_Process') {
        $f[[int]$p.ProcessId] = [pscustomobject]@{ Id = [int]$p.ProcessId; Padre = [int]$p.ParentProcessId; Sessione = [int]$p.SessionId; Nome = $p.Name -replace '\.exe$', ''; Percorso = $p.ExecutablePath; Secondi = ($p.KernelModeTime + $p.UserModeTime) / 1e7 }
    }
    return $f
}

# Non si toccano mai: audio, sistema, voce, registrazione, overlay e anti-cheat
$ProteggiBase = 'System', 'System Idle Process', 'Registry', 'Memory Compression', 'audiodg', 'dwm', 'csrss', 'wininit', 'winlogon', 'services', 'lsass', 'svchost', 'explorer', 'fontdrvhost',
    'discord', 'obs64', 'obs32', 'steam', 'teamspeak3', 'ts3client_win64', 'rtss', 'rtsshooksloader64', 'encoderserver', 'encoderserver64', 'msiafterburner', 'nvcontainer', 'nvidia share', 'nvidia overlay', 'presentmon*',
    'easyanticheat*', 'beservice*', 'battleye*', 'vgc', 'vgtray', 'faceit*', 'gameguard*', 'xigncode*', 'sunshine', 'apollo', 'vrserver', 'vrcompositor',
    'playhush*', 'spotify', 'taskmgr', 'voicemeeter*', 'steelseries*', 'lghub*', 'razer*', 'icue*', 'ds4windows', 'dsx', 'rewasd*', 'joytokey', 'gamebar*', 'gamingservices*', 'xboxpcapp*', 'losslessscaling', 'gameinput*', '*audio*', 'nordvpn*', '*vpn*', 'wireguard', 'tailscale*',
    # chi può avviare un gioco: un programma nato da uno rallentato eredita la sua priorità, e il gioco partirebbe in fondo alla fila
    '*launcher*', 'galaxyclient*', 'playnite*', 'eadesktop', 'eabackgroundservice', 'upc', 'ubisoftconnect', 'battle.net', 'heroic', 'streamdeck*', 'powertoys*', 'microsoft.cmdpal*', 'cmd', 'powershell', 'pwsh', 'windowsterminal'

function Protetto($nome) { foreach ($n in $ProteggiBase + $Cfg.bilanciamento.proteggi) { if ($nome -like $n) { return $true } }; return $false }

# Chi disturba: solo se il processore è davvero carico, e solo chi ne usa tanto. Il gioco e la sua famiglia sono esclusi.
# Il consumo si somma per programma: col processore conteso ogni singolo processo ne ottiene poco e da solo sembrerebbe innocuo.
# Chi è già frenato ($gia) si giudica solo dal suo consumo: frenandolo il processore si scarica, e liberarlo per questo lo farebbe ricominciare.
function Scegli-Disturbatori($prima, $dopo, $secondi, $nCore, $g, $cfgB, $gia = @()) {
    $tot = 0; $candidati = @()
    $cartella = if ($dopo[$g.Id] -and $dopo[$g.Id].Percorso) { (Split-Path $dopo[$g.Id].Percorso) + '\*' } else { $null }
    foreach ($p in $dopo.Values) {
        if ($p.Id -eq 0 -or -not $prima[$p.Id] -or $prima[$p.Id].Nome -ne $p.Nome) { continue }
        $core = ($p.Secondi - $prima[$p.Id].Secondi) / $secondi
        $tot += $core
        if ($core -lt 0.02 -or $p.Id -eq $g.Id -or $p.Padre -eq $g.Id -or $p.Id -eq $PID) { continue }
        if ($dopo[$g.Id] -and $dopo[$g.Id].Padre -eq $p.Id) { continue }
        if ($cartella -and $p.Percorso -like $cartella) { continue }
        $protetto = $false
        foreach ($n in $ProteggiBase + $cfgB.proteggi) { if ($p.Nome -like $n) { $protetto = $true; break } }
        if (-not $protetto) { $candidati += [pscustomobject]@{ Id = $p.Id; Nome = $p.Nome; Core = $core } }
    }
    $scarico = 100 * $tot / $nCore -lt $cfgB.cpuTotaleMinima
    foreach ($n in ($candidati | Group-Object Nome)) {
        if ($scarico -and $gia -notcontains $n.Name) { continue }
        $somma = ($n.Group | Measure-Object Core -Sum).Sum
        if ($somma -ge $cfgB.coreMinimi) { [pscustomobject]@{ Nome = $n.Name; Core = [math]::Round($somma, 1); Ids = @($n.Group.Id) } }
    }
}

# Con un avviso della vedetta si rifà il conto da quando ha cominciato a vedere il problema: le letture di fila le ha già contate lei.
# Chi si è calmato si guarda solo nel giro normale.
$script:Vedetta = $null
function Bilancia($g, $avviso) {
    if (-not $Cfg.bilanciamento.attivo) { return }
    $classe = if ($Cfg.sfondo.attivo) { 'Idle' } else { 'BelowNormal' }   # se lo sfondo è già un gradino sotto, chi esagera scende all'ultimo
    $ora = Get-Date; $dopo = Foto-Processi
    $prima = if ($avviso) { $avviso.Prima } else { $g.Foto }
    if ($prima) {
        $secondi = if ($avviso) { $avviso.Secondi } else { ($ora - $g.FotoOra).TotalSeconds }
        $dist = @(Scegli-Disturbatori $prima $dopo ([math]::Max(0.5, $secondi)) ([Environment]::ProcessorCount) $g $Cfg.bilanciamento @($g.Frenati.Keys))
        Adotta-Core $dopo $g.Id
        $nomi = @($dist | ForEach-Object { $_.Nome })
        foreach ($d in $dist) {
            if ($avviso) { if ($avviso.Nomi -notcontains $d.Nome) { continue } }
            else { $g.Conta[$d.Nome] = 1 + $g.Conta[$d.Nome]; if ($g.Conta[$d.Nome] -lt $Cfg.bilanciamento.letture) { continue } }
            $nuovi = @($d.Ids | Where-Object { Cambia-Priorita $_ $d.Nome $classe })
            $spostati = @(Limita-Core @($d.Ids | ForEach-Object { [pscustomobject]@{ Id = $_; Nome = $d.Nome } }) $d.Nome)
            if (-not $nuovi -and -not $spostati) { continue }
            if (-not $g.Frenati.ContainsKey($d.Nome)) { $g.Frenati[$d.Nome] = @{ Calma = 0; Ids = @() }; Scrivi "  Bilanciamento: $($d.Nome) usava $($d.Core) thread, ora cede il passo al gioco$(if ($spostati) { " e resta su $($Cfg.bilanciamento.coreConcessi) core" })" }
            $g.Frenati[$d.Nome].Ids += $nuovi
        }
        if ($script:Vedetta) { foreach ($n in @($g.Frenati.Keys) + @($avviso.Nomi | Where-Object { $_ -and (Protetto $_) })) { $script:Vedetta.Ignora($n) } }
    }
    if ($prima -and -not $avviso) {
        foreach ($n in @($g.Conta.Keys)) { if ($nomi -notcontains $n) { $g.Conta.Remove($n) } }
        # Chi si calma per 3 letture torna subito come prima
        foreach ($n in @($g.Frenati.Keys)) {
            if ($nomi -contains $n) { $g.Frenati[$n].Calma = 0; continue }
            $g.Frenati[$n].Calma++
            if ($g.Frenati[$n].Calma -ge 3) { Rimetti-Priorita $g.Frenati[$n].Ids; Rimetti-Core { $_.capo -eq $n }; $g.Frenati.Remove($n); if ($script:Vedetta) { $script:Vedetta.Riguarda($n) }; Scrivi "  Bilanciamento: $n si è calmato, torna come prima" }
        }
    }
    Segna 'processore' $(if ($g.Frenati.Count) { "Frenati adesso$(if (@((Leggi-Stato).core).Count) { ", su $($Cfg.bilanciamento.coreConcessi) core" }): $(@($g.Frenati.Keys) -join ', ')" } else { 'Nessun programma disturba il gioco' })
    if (-not $avviso) { $g.Foto = $dopo; $g.FotoOra = $ora }
}

function Rallenta-Fissi {
    if (-not $Cfg.rallentaSempre.Count) { return }
    $n = 0
    foreach ($p in Get-Process -Name $Cfg.rallentaSempre -ErrorAction SilentlyContinue) { if (Cambia-Priorita $p.Id $p.ProcessName 'Idle') { $n++ } }
    if ($n) { Scrivi "  Priorità minima a $n programmi in background" }
}

# Tutto ciò che non è il gioco passa dopo il gioco: solo programmi dell'utente, mai Windows, audio, voce, periferiche o anti-cheat
function Scegli-Sfondo($foto, $idGioco, $sessione, $anchePadre = $false) {
    $g = $foto[$idGioco]; $cartella = if ($g -and $g.Percorso) { (Split-Path $g.Percorso) + '\*' }
    foreach ($p in $foto.Values) {
        if (-not $p.Percorso -or $p.Sessione -ne $sessione -or $p.Id -eq $PID -or $p.Id -eq $idGioco -or $p.Padre -eq $idGioco -or ($g -and $g.Padre -eq $p.Id)) { continue }
        if ($p.Percorso -like "$env:WINDIR\*" -or ($cartella -and $p.Percorso -like $cartella) -or (Percorso-Gioco $p.Percorso) -or (-not $anchePadre -and (Protetto $p.Nome))) { continue }
        $p
    }
}
function Frena-Sfondo($g) {
    if (-not $Cfg.sfondo.attivo) { return }
    $foto = Foto-Processi; Adotta-Figli $foto $g.Id
    $n = @(Abbassa-Priorita @(Scegli-Sfondo $foto $g.Id ([Diagnostics.Process]::GetCurrentProcess().SessionId)) 'BelowNormal').Count
    if ($n -and -not $g.Sfondo) { Scrivi "  Priorità al gioco: $n processi in background passano dopo" }
    $g.Sfondo += $n; Segna 'priorita' "$(@((Leggi-Stato).priorita).Count) processi in background passano dopo il gioco"
}

# ---------- Programmi da chiudere e riaprire ----------

# Si chiede di chiudersi con le buone, mai a forza: potrebbe esserci un lavoro da salvare
$Browser = 'brave', 'chrome', 'msedge', 'vivaldi', 'opera', 'chromium'
# Con «chiudiAltri» questi restano comunque: chiamate, copie di sicurezza, strumenti che servono al gioco, installazioni in corso
$MaiDaSoli = 'teams', 'ms-teams', 'zoom', 'skype', 'mumble', 'googledrivefs', 'onedrive', 'dropbox', 'wemod', 'curseforge*', 'vortex', 'modorganizer', 'cheatengine*', 'simhub*', 'opentrack', 'trackir*', 'hwinfo*', 'wallpaper*', 'handbrake*', 'ffmpeg*',
    'radeonsoftware', 'nvidia app', '*setup*', '*install*', '*updat*', 'unins*', 'msiexec'
$script:InAttesa = @()
$script:UltimaChiusura = [datetime]::MinValue

# Il processo principale di un programma: ha una finestra, anche nascosta, e non è figlio di un altro con lo stesso nome. Un comando nel terminale non ne ha.
function Principali($nome, $foto) {
    foreach ($p in $foto.Values) { if ($p.Nome -eq $nome -and -not ($foto[$p.Padre] -and $foto[$p.Padre].Nome -eq $nome) -and [PlayHush.Chiusura]::Finestre($p.Id)) { $p } }
}

# Perché non chiuderlo adesso. Vuoto = si può
function Al-Lavoro($nome, $core = 0) {
    if ($nome -eq 'claude') {
        # Claude Code scrive qui se una chat lavora. Mezzo minuto di margine tra una risposta e l'altra
        foreach ($f in Get-ChildItem "$env:USERPROFILE\.claude\sessions\*.json" -ErrorAction SilentlyContinue) {
            try { $j = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 | ConvertFrom-Json } catch { return 'una chat sta lavorando' }
            if (-not (Get-Process -Id $j.pid -ErrorAction SilentlyContinue | Where-Object ProcessName -eq 'claude')) { continue }
            if ($j.status -ne 'idle' -or ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() - [long]$j.statusUpdatedAt) -lt 30000) { return 'una chat sta lavorando' }
        }
    } elseif ($nome -in $Browser) {
        $dove = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Folders' -ErrorAction SilentlyContinue).'{374DE290-123F-4565-9164-39C4925E467B}'
        if ($dove -and (Get-ChildItem -LiteralPath $dove -Filter *.crdownload -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -gt (Get-Date).AddMinutes(-2) })) { return 'sta scaricando' }
    } elseif ($core -ge 0.5) { return 'sta lavorando' }
    return ''
}

function Con-Finestra($id) { [PlayHush.Chiusura]::Finestre($id) -eq 2 }
# Gli altri programmi con una finestra aperta: mai Windows, i protetti, il gioco, la sua cartella e chi lo ha avviato
function Altri-Programmi($g, $foto) {
    $avi = @(); $p = $foto[$g.Id]; while ($p -and $avi -notcontains $p.Nome) { $avi += $p.Nome; $p = $foto[$p.Padre] }
    foreach ($n in Scegli-Sfondo $foto $g.Id ([Diagnostics.Process]::GetCurrentProcess().SessionId) | Group-Object Nome) {
        if ($avi -contains $n.Name -or @($MaiDaSoli | Where-Object { $n.Name -like $_ }).Count) { continue }
        if (@($n.Group | Where-Object { Con-Finestra $_.Id }).Count) { $n.Name }
    }
}

function Chiudi-Uno($nome, $principali) {
    $id = @($principali.Id); $vivi = { @(Get-Process -Id $id -ErrorAction SilentlyContinue | Where-Object ProcessName -eq $nome) }
    $aspetta = { param($s) $fine = (Get-Date).AddSeconds($s); while ((Get-Date) -lt $fine -and (& $vivi)) { Start-Sleep -Milliseconds 250 } }
    if ($nome -eq 'Docker Desktop') { $null = Comando 'docker' 'desktop stop --timeout 60' 75; & $aspetta 10; return -not (& $vivi) }
    # Con la X un browser dimentica le finestre chiuse prima dell'ultima: gli si chiede di uscire tutto insieme
    if ($nome -notin $Browser) { foreach ($x in $id) { [PlayHush.Chiusura]::ConLaX($x) }; & $aspetta 8 }
    # Nessuna finestra rimasta: non c'è una domanda in sospeso, si è solo nascosto vicino all'orologio
    foreach ($p in & $vivi) { if ($nome -in $Browser -or [PlayHush.Chiusura]::Finestre($p.Id) -lt 2) { $null = [PlayHush.Chiusura]::ComeAlloSpegnimento($p.Id) } }
    & $aspetta 8
    return -not (& $vivi)
}

function Chiudi-Programmi($g, $solo) {
    $foto = Foto-Processi; $nomi = @($solo); $core = @{}
    if (-not $solo) {
        $nomi = @($Cfg.chiudiProgrammi); $altri = @(if ($Cfg.chiudiAltri -and $g) { Altri-Programmi $g $foto })
        $nomi += @($altri | Where-Object { $nomi -notcontains $_ })
    } else { $altri = $nomi }
    if (@($altri | Where-Object { $Cfg.chiudiProgrammi -notcontains $_ })) {
        Start-Sleep 2; $dopo = Foto-Processi
        foreach ($p in $dopo.Values) { if ($foto[$p.Id] -and $foto[$p.Id].Nome -eq $p.Nome) { $core[$p.Nome] += ($p.Secondi - $foto[$p.Id].Secondi) / 2 } }
    }
    $chiusi = @(); $attesa = @(); $prima = Ram-Libera
    foreach ($nome in $nomi) {
        if (Protetto $nome) { Scrivi "  $nome è protetto: non lo chiudo"; continue }
        $p = @(Principali $nome $foto); if (-not $p) { if (-not $solo -and @($foto.Values | Where-Object Nome -eq $nome).Count) { Scrivi "  $nome non ha finestre: lo lascio aperto" }; continue }
        $motivo = Al-Lavoro $nome $(if ($Cfg.chiudiProgrammi -contains $nome) { 0 } else { $core[$nome] })
        if ($motivo) { $attesa += $nome; if (-not $solo) { Scrivi "  $nome resta aperto: $motivo. Riprovo tra poco" }; continue }
        $store = [PlayHush.Chiusura]::NomeStore($p[0].Id); $file = "$($p[0].Percorso)"
        if ($store) { $file = "$nome|shell:AppsFolder\$store" }
        if (-not $file -or (-not $store -and $file -like '*\WindowsApps\*')) { Scrivi "  $nome non si potrebbe riaprire da solo: lo lascio aperto"; continue }
        $s = Leggi-Stato; if ($s.programmi -notcontains $file) { $s.programmi = @($s.programmi) + $file; Salva-Stato $s }
        $albero = @($p.Id); do { $n = $albero.Count; $albero += @($foto.Values | Where-Object { $albero -contains $_.Padre -and $albero -notcontains $_.Id } | ForEach-Object Id) } while ($albero.Count -gt $n)
        [PlayHush.Chiusura]::Sorveglia([int[]]$albero, 30)
        $uscito = Chiudi-Uno $nome $p; $script:UltimaChiusura = Get-Date
        if ($uscito) { Scrivi "  Chiuso $nome, si riapre dopo il gioco"; $chiusi += $nome }
        else {
            Scrivi "  $nome non si è chiuso (forse ha qualcosa da salvare): lo lascio aperto"
            $s = Leggi-Stato; $s.programmi = @($s.programmi | Where-Object { $_ -ne $file }); Salva-Stato $s
        }
    }
    $script:InAttesa = $attesa
    if ($chiusi) { $script:Chiusi = @(if ($solo) { $script:Chiusi }) + $chiusi; Segna 'programmi' "Chiusi: $($script:Chiusi -join ', ')"; Scrivi "  RAM libera dopo le chiusure: da $prima a $(Ram-Libera) GB" }
}
# A ogni giro, senza aspettare il minuto: meglio chiudere durante il caricamento che a gioco iniziato.
# Solo chi è scelto per nome: per gli altri bisogna misurare quanto lavorano, e basta una volta al minuto.
function Riprova-Chiusure($g) {
    $pronti = @($script:InAttesa | Where-Object { $Cfg.chiudiProgrammi -contains $_ -and -not (Al-Lavoro $_) }); if (-not $pronti) { return }
    $resto = @($script:InAttesa | Where-Object { $pronti -notcontains $_ })
    Chiudi-Programmi $g $pronti; $script:InAttesa = @($script:InAttesa) + $resto
}
# Docker, riavviato da qui, mostra la sua finestra: si chiude con la X e resta vicino all'orologio, com'era
function Nascondi-Docker {
    $fine = (Get-Date).AddSeconds(12)
    while ((Get-Date) -lt $fine) {
        $v = @(Get-Process 'Docker Desktop' -ErrorAction SilentlyContinue | Where-Object { [PlayHush.Chiusura]::Finestre($_.Id) -eq 2 })
        if ($v) { Start-Sleep 1; foreach ($p in $v) { [PlayHush.Chiusura]::ConLaX($p.Id) }; return }
        Start-Sleep -Milliseconds 500
    }
}
function Riapri-Programmi {
    $s = Leggi-Stato
    foreach ($f in @($s.programmi)) {
        $nome, $comando = if ($f -like '*|*') { $f.Split('|', 2) } else { [IO.Path]::GetFileNameWithoutExtension($f); $f }
        $foto = Foto-Processi; if (@(Principali $nome $foto).Count -or ($f -notlike '*|*' -and -not (Test-Path -LiteralPath $f))) { continue }
        try {
            if ($nome -eq 'Docker Desktop') { $null = Comando 'docker' 'desktop start --detach' 30; if ($Codice -ne 0) { Start-Process -FilePath $comando }; Nascondi-Docker }
            elseif ($nome -in $Browser) { Start-Process -FilePath $comando -ArgumentList '--restore-last-session' -WindowStyle Minimized }
            else { Start-Process -FilePath $comando -WindowStyle Minimized }
            Scrivi "  Riaperto $nome"
        } catch { Scrivi "  $nome non riaperto: $($_.Exception.Message)" }
    }
    $s.programmi = @(); Salva-Stato $s
}

# ---------- Piano energetico ----------

function Piano-Attivo { if ("$(Comando 'powercfg' '/getactivescheme')" -match '([0-9a-f]{8}-[0-9a-f-]{27})') { $Matches[1] } }
function Cambia-Piano {
    if (-not $Cfg.pianoEnergia) { return }
    $ora = Piano-Attivo; if (-not $ora -or $ora -eq $Cfg.pianoEnergia) { return }
    $s = Leggi-Stato; if (-not $s.piano) { $s.piano = $ora; Salva-Stato $s }
    $null = Comando 'powercfg' "/setactive $($Cfg.pianoEnergia)"
    Scrivi $(if ($Codice -eq 0) { '  Piano energetico cambiato per il gioco' } else { '  Piano energetico NON cambiato: controlla pianoEnergia' })
}
function Rimetti-Piano { $s = Leggi-Stato; if ($s.piano) { $null = Comando 'powercfg' "/setactive $($s.piano)"; $s.piano = ''; Salva-Stato $s; Scrivi '  Piano energetico rimesso com''era' } }

# ---------- RAM ----------

function Ram-Totale { if (-not $script:RamTot) { $script:RamTot = [math]::Round((Get-CimInstance Win32_OperatingSystem -Property TotalVisibleMemorySize).TotalVisibleMemorySize / 1MB, 1) }; $script:RamTot }
# RAM quasi finita: si dice una volta per partita, con i programmi che ne tengono di più. Chiuderli resta una scelta di chi gioca.
function Controlla-Ram($g, $libera) {
    if ($g.RamPiena -or $libera -ge (Ram-Totale) * 0.1) { return }
    $g.RamPiena = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Id -ne $g.Id -and $_.ProcessName -notin 'svchost', 'Memory Compression', 'System', 'dwm', 'MsMpEng', 'explorer' } | Group-Object ProcessName |
        ForEach-Object { [pscustomobject]@{ Nome = $_.Name; GB = ($_.Group | Measure-Object PrivateMemorySize64 -Sum).Sum / 1GB } } | Sort-Object GB -Descending | Select-Object -First 3 | ForEach-Object { "$($_.Nome) $([math]::Round($_.GB, 1)) GB" }) -join ', '
    $t = "RAM quasi finita: liberi $libera GB su $(Ram-Totale). Ne usano di più: $($g.RamPiena)"
    if ($g.Modo -eq 'attiva') { Avvisa $t; Segna 'ram' $t 'attenzione' } else { Scrivi "  $t" }
}
function Ram-Libera { [math]::Round((Get-CimInstance Win32_OperatingSystem -Property FreePhysicalMemory).FreePhysicalMemory / 1MB, 1) }

# Sposta fuori dalla RAM le pagine che i programmi scelti tengono ferme. Restano aperti e le riprendono quando servono.
function Alleggerisci-Ram {
    $elenco = @()
    if ($Cfg.alleggerisciRam.Count) { $elenco += @(Get-Process -Name $Cfg.alleggerisciRam -ErrorAction SilentlyContinue) }
    if ($Cfg.alleggerisciComandi.Count) {
        foreach ($p in Get-CimInstance Win32_Process -Property ProcessId, CommandLine) {
            foreach ($c in $Cfg.alleggerisciComandi) { if ($p.CommandLine -like $c -and $p.ProcessId -ne $PID) { $elenco += @(Get-Process -Id $p.ProcessId -ErrorAction SilentlyContinue); break } }
        }
    }
    if (-not $elenco) { return }
    if (-not ('PlayHush.Memoria' -as [type])) { Add-Type -Namespace PlayHush -Name Memoria -MemberDefinition '[DllImport("psapi.dll")] public static extern bool EmptyWorkingSet(IntPtr h);' }
    $prima = Ram-Libera; $ok = 0
    foreach ($p in $elenco) { try { if ([PlayHush.Memoria]::EmptyWorkingSet($p.Handle)) { $ok++ } } catch { } }
    Start-Sleep -Seconds 2
    Scrivi "  RAM libera: da $prima a $(Ram-Libera) GB (alleggeriti $ok programmi, nessuno chiuso)"
    Segna 'ram' "RAM libera da $prima a $(Ram-Libera) GB"
}

# ---------- Misura dei fotogrammi ----------

# Prima la cartella del programma aperto, poi quella annotata in Windows: ne può restare una vecchia di un'altra installazione
function Cartelle-RivaTuner {
    @(  (Get-CimInstance Win32_Process -Filter "Name='RTSS.exe'" -Property ExecutablePath -ErrorAction SilentlyContinue).ExecutablePath
        foreach ($k in 'HKLM:\SOFTWARE\WOW6432Node\Unwinder\RTSS', 'HKLM:\SOFTWARE\Unwinder\RTSS') { (Get-ItemProperty $k -ErrorAction SilentlyContinue).InstallPath }
        "${env:ProgramFiles(x86)}\RivaTuner Statistics Server"
    ) | Where-Object { $_ } | ForEach-Object { if ($_ -like '*.exe') { Split-Path $_ } else { "$_".TrimEnd('\') } } | Select-Object -Unique
}
function Versione-PresentMon($f) { if ((Split-Path $f -Leaf) -match '(\d+)\.(\d+)(\.\d+)?') { [version]$Matches[0] } else { [version]'0.0' } }
function Trova-PresentMon {
    if ($Cfg.fotogrammi.presentMon) { if (Test-Path -LiteralPath $Cfg.fotogrammi.presentMon) { return $Cfg.fotogrammi.presentMon }; Scrivi "PresentMon non trovato in $($Cfg.fotogrammi.presentMon)"; return $null }
    # Vince la versione più recente tra quella messa nella cartella dei dati e quella di RivaTuner
    $f = @("$Dati\PresentMon-2*-x64.exe") + @(Cartelle-RivaTuner | ForEach-Object { "$_\Plugins\Client\PresentMonDataProvider\PresentMon-2*-x64.exe" }) | ForEach-Object { Get-ChildItem $_ -ErrorAction SilentlyContinue } | Sort-Object { Versione-PresentMon $_.FullName } -Descending | Select-Object -First 1
    if ($f) { return $f.FullName }
    $cmd = Get-Command 'PresentMon*.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
}

# Millisecondi di ogni fotogramma. Se il gioco ha più superfici si tiene quella con più fotogrammi.
# In $script:Presentazione resta come arrivano allo schermo: direttamente («Independent Flip») o passando dal compositore di Windows («Composed»).
function Leggi-Fotogrammi($csv) {
    $gruppi = @{}; $modi = @{}; $somme = @{}; $iMs = -1; $iSup = -1; $script:Presentazione = ''; $script:Campione = $null
    $fl = [Globalization.NumberStyles]::Float; $inv = [cultureinfo]::InvariantCulture; $x = 0.0
    $r = New-Object IO.StreamReader $csv
    try {
        $testa = "$($r.ReadLine())".Split(',')
        $iMs = [array]::IndexOf($testa, 'MsBetweenPresents'); $iSup = [array]::IndexOf($testa, 'SwapChainAddress'); $iModo = [array]::IndexOf($testa, 'PresentMode')
        $iGpu = [array]::IndexOf($testa, 'MsGPUBusy'); $iCpu = [array]::IndexOf($testa, 'MsCPUBusy'); $iSim = [array]::IndexOf($testa, 'MsBetweenSimulationStart')
        if ($iMs -lt 0 -or $iSup -lt 0) { return @() }
        while ($null -ne ($riga = $r.ReadLine())) {
            $c = $riga.Split(','); $ms = 0.0
            if ($c.Length -ne $testa.Length -or -not [double]::TryParse($c[$iMs], 'Float', [cultureinfo]::InvariantCulture, [ref]$ms) -or $ms -le 0) { continue }
            if (-not $gruppi.ContainsKey($c[$iSup])) { $gruppi[$c[$iSup]] = New-Object Collections.Generic.List[double]; $somme[$c[$iSup]] = New-Object double[] 5 }
            $gruppi[$c[$iSup]].Add($ms); $s = $somme[$c[$iSup]]; $s[0] += $ms
            if ($iGpu -ge 0 -and [double]::TryParse($c[$iGpu], $fl, $inv, [ref]$x)) { $s[1] += $x }
            if ($iCpu -ge 0 -and [double]::TryParse($c[$iCpu], $fl, $inv, [ref]$x)) { $s[2] += $x }
            if ($iSim -ge 0 -and [double]::TryParse($c[$iSim], $fl, $inv, [ref]$x) -and $x -gt 0) { $s[3] += $x; $s[4]++ }
            if ($iModo -ge 0) { $modi["$($c[$iSup])|$($c[$iModo])"]++ }
        }
    } finally { $r.Dispose() }
    if (-not $gruppi.Count) { return @() }
    $sup = ($gruppi.GetEnumerator() | Sort-Object { $_.Value.Count } -Descending | Select-Object -First 1).Key
    $m = $modi.GetEnumerator() | Where-Object { $_.Key -like "$sup|*" } | Sort-Object Value -Descending | Select-Object -First 1
    if ($m) { $script:Presentazione = $m.Key.Split('|')[1] }
    $s = $somme[$sup]
    if ($s[1] -gt 0) {
        # Fotogrammi veri: quelli in cui il gioco ha calcolato una scena nuova. Valgono solo se coprono quasi tutto il tempo misurato.
        $veri = if ($s[4] -ge 50 -and $s[3] / $s[0] -gt 0.8 -and $s[3] / $s[0] -lt 1.2) { [math]::Round(1000 * $s[4] / $s[3], 1) } else { 0 }
        $script:Campione = [pscustomobject]@{ Ms = $s[0]; Video = [math]::Min(100, 100 * $s[1] / $s[0]); Processore = [math]::Min(100, 100 * $s[2] / $s[0]); Veri = $veri }
    }
    return $gruppi[$sup].ToArray()
}

# FPS medi, 1% low (media dell'1% di fotogrammi più lenti) e scatti: fotogrammi lunghi almeno 2,5 volte il normale e oltre 20 ms
function Conti-Fotogrammi([double[]]$ms) {
    if (-not $ms -or $ms.Count -lt 100) { return $null }
    $o = [double[]]$ms.Clone(); [array]::Sort($o); [array]::Reverse($o)
    $tot = 0.0; foreach ($x in $o) { $tot += $x }
    $n = [math]::Ceiling($o.Count * 0.01); $lenti = 0.0; for ($i = 0; $i -lt $n; $i++) { $lenti += $o[$i] }
    $soglia = [math]::Max(20, 2.5 * $o[[int]($o.Count / 2)]); $scatti = 0; foreach ($x in $o) { if ($x -lt $soglia) { break }; $scatti++ }
    [pscustomobject]@{ Fps = [math]::Round(1000 * $o.Count / $tot, 1); Low1 = [math]::Round(1000 * $n / $lenti, 1); PeggioreMs = [math]::Round($o[0], 1); Dispersione = 100 * ($o[[int][math]::Floor($o.Count * 0.25)] - $o[[int][math]::Floor($o.Count * 0.75)]) / $o[[int]($o.Count / 2)]; ScattiAlMinuto = [math]::Round($scatti / ($tot / 60000), 2) }
}

# Limiti di FPS conosciuti, dal più basso: RivaTuner, Pannello NVIDIA e, per ultimo, lo schermo
function Limiti-Fps($nv, $rivaTuner, $hz = 0) {
    $n = (Valore-Nv $nv $NvLimite) -band 0x3FF
    @(if ($rivaTuner) { [pscustomobject]@{ Dove = 'RivaTuner'; Fps = $rivaTuner } }; if ($n) { [pscustomobject]@{ Dove = 'nel Pannello NVIDIA'; Fps = $n } }; if ($hz) { [pscustomobject]@{ Dove = 'dello schermo'; Fps = $hz } }) | Sort-Object Fps
}

# Che cosa ha tenuto fermi gli FPS in un campione. Soglie prese da misure vere:
#   frena la scheda: scheda 100%, processore 2-5% | frena il processore: 68% e 99% | limite: tempi tutti uguali e processore che aspetta
function Trova-Freno($campione, $conta, $limiti) {
    if (-not $campione -or -not $conta) { return '' }
    $pieno = $campione.Video -ge 97 -and $campione.Processore -lt 30
    if (-not $pieno) {
        foreach ($l in $limiti) { if ($conta.Fps -ge $l.Fps * 0.97 -and $conta.Fps -le $l.Fps * 1.015) { return "limite $($l.Fps) $($l.Dove)" } }
        if ($conta.Dispersione -lt 4) { foreach ($n in 30, 40, 48, 50, 60, 72, 75, 90, 100, 120, 144, 165, 180, 240) { if ([math]::Abs($conta.Fps / $n - 1) -lt 0.015) { return "limite $n" } } }
    }
    if ($campione.Video -ge 92) { return 'scheda video' }
    # Con i fotogrammi generati il tempo del processore è quello di chi li distribuisce, non del gioco: basta che la scheda aspetti
    if ($campione.Video -lt 90 -and ($campione.Processore -ge 60 -or ($campione.Veri -and $campione.Veri -lt $conta.Fps * 0.8))) { return 'processore' }
    return 'misto'
}

# Un campione ogni tanto: registrare sempre peserebbe decine di MB all'ora. Il file grezzo si cancella appena letto.
function Misura-Fotogrammi($g) {
    if (-not $script:PresentMon) { return }
    if ($g.Pm) {
        if (-not $g.Pm.HasExited) { return }
        $csv = $g.PmFile
        try {
            # Un programma che si chiude fa scattare il gioco per colpa nostra: quel campione non racconta la partita
            if ($script:UltimaChiusura -gt $g.PmInizio) { Scrivi '  Misura scartata: si stavano chiudendo dei programmi'; $g.PmProssimo = Get-Date }
            elseif (Test-Path -LiteralPath $csv) { $f = @(Leggi-Fotogrammi $csv); if ($f.Count) { $g.Ms.AddRange([double[]]$f); $g.Ultima = Conti-Fotogrammi $f; $g.Presentazione = $script:Presentazione; Aggiungi-Campione $g $script:Campione $g.Ultima; Controlla-Presentazione $g; Pubblica } }
            elseif ($g.Pm.ExitCode -ne 0 -and -not $script:PmMuto) { Scrivi '  PresentMon non ha registrato: serve il permesso di Windows, si dà da Controllo PC'; $script:PmMuto = $true }
        } catch { Scrivi "  fotogrammi non letti: $($_.Exception.Message)" }
        Remove-Item -LiteralPath $csv -ErrorAction SilentlyContinue
        $g.Pm = $null
    } elseif ((Get-Date) -ge $g.PmProssimo -and (Get-Date) -ge $script:UltimaChiusura.AddSeconds(20)) {
        $g.PmInizio = Get-Date; $g.PmProssimo = (Get-Date).AddSeconds($Cfg.fotogrammi.ogniSecondi)
        $g.PmFile = "$Dati\fotogrammi-$($g.Id).csv"
        Remove-Item -LiteralPath $g.PmFile -ErrorAction SilentlyContinue
        try {
            $g.Pm = Start-Process $script:PresentMon "--process_id $($g.Id) --output_file `"$($g.PmFile)`" --timed $([int]$Cfg.fotogrammi.durataSecondi) --terminate_after_timed --no_console_stats$(if ((Versione-PresentMon $script:PresentMon) -ge [version]'2.4') { ' --track_pc_latency' }) --session_name PlayHush --stop_existing_session" -WindowStyle Hidden -PassThru
            [void]$g.Pm.Handle   # senza, PowerShell 5.1 perde il codice di uscita
        } catch { Scrivi "  PresentMon non parte: $($_.Exception.Message)"; $script:PresentMon = $null }
    }
}

function Aggiungi-Campione($g, $campione, $conta) {
    if (-not $campione -or -not $conta) { return }
    if ($null -eq $g.Limiti) { $hz = (Get-CimInstance Win32_VideoController -Property CurrentRefreshRate -ErrorAction SilentlyContinue | Measure-Object CurrentRefreshRate -Maximum).Maximum; $g.Limiti = @(Limiti-Fps (Leggi-Nvidia) (Limite-RivaTuner) ([int]$hz)) }
    $g.Campioni.Add([pscustomobject]@{ Ms = $campione.Ms; Video = $campione.Video; Processore = $campione.Processore; Veri = $campione.Veri; Fps = $conta.Fps; Freno = Trova-Freno $campione $conta $g.Limiti })
}

function Chiudi-Misura($g) {
    if (-not $g.Pm) { return }
    if (-not $g.Pm.HasExited) {
        # Chiede a PresentMon di fermarsi per bene, così il file è completo
        Start-Process $script:PresentMon '--terminate_existing_session --session_name PlayHush' -WindowStyle Hidden -Wait -ErrorAction SilentlyContinue
        if (-not $g.Pm.WaitForExit(5000)) { try { $g.Pm.Kill() } catch { } }
    }
    Misura-Fotogrammi $g
}

# ---------- Inizio, fine e ripristino ----------

function Scegli-Modo($nome) {
    if ($Cfg.modo -ne 'alterna') { return $Cfg.modo }
    $ultima = if (Test-Path -LiteralPath $FilePartite) { Import-Csv -LiteralPath $FilePartite -Delimiter ';' -Encoding UTF8 | Where-Object { $_.Gioco -eq $nome } | Select-Object -Last 1 }
    if ($ultima -and $ultima.Modo -eq 'attiva') { 'osserva' } else { 'attiva' }
}

function Nuova-Partita($t) {
    [pscustomobject]@{
        Id = $t.Id; Nome = $t.Nome; Percorso = "$($t.Percorso)"; Presentazione = ''; Inizio = Get-Date; Modo = Scegli-Modo $t.Nome; UltimoUso = Get-Date; UltimoControllo = Get-Date
        Watt = New-Object Collections.Generic.List[double]; Limite = New-Object Collections.Generic.List[double]; Gradi = New-Object Collections.Generic.List[double]
        Video = New-Object Collections.Generic.List[double]; Ram = New-Object Collections.Generic.List[double]; Ms = New-Object Collections.Generic.List[double]
        Ultima = $null; Titolo = Titolo-Gioco $t.Percorso $t.Nome; LiberatiGB = 0.0; Sfondo = 0; PiccoGB = 0.0; ModelliRimasti = $false; Foto = $null; FotoOra = $null; Conta = @{}; Frenati = @{}
        Campioni = New-Object Collections.Generic.List[object]; Limiti = $null; VideoTotale = 0; RamPiena = ''; Pm = $null; PmFile = ''; PmInizio = Get-Date; PmProssimo = (Get-Date).AddSeconds([math]::Min(60, $Cfg.fotogrammi.ogniSecondi))
    }
}

function Entra-In-Gioco($g, $descr) {
    Scrivi "GIOCO rilevato: $descr - modo $($g.Modo)"
    $script:Fatto = @{}; $script:OllamaMuto = $false; $script:ComfyLiberato = $false; $script:PmMuto = $false
    if ($g.Modo -ne 'attiva') { if (Test-Path -LiteralPath $FileStato) { $null = Ripristina }; try { Controlla-Disco $g } catch { Scrivi "  disco non controllato: $($_.Exception.Message)" }; return }   # la misura «senza» deve partire dal PC com'è di solito
    if (-not (Test-Path -LiteralPath $FileStato)) { Salva-Stato @{ contenitori = @(); priorita = @() } }; $script:InAttesa = @()
    # Il gioco non si tocca mai. Unica eccezione: se prima di riconoscerlo era stato frenato come un programma qualsiasi, gli si ridà ciò che gli era stato tolto
    $s = Leggi-Stato
    if (@($s.priorita | Where-Object { $_.id -eq $g.Id }).Count) { Rimetti-Priorita @($g.Id) }
    if (@($s.core | Where-Object { $_.id -eq $g.Id }).Count) { Rimetti-Core { $_.id -eq $g.Id } }
    # Un errore in un passo non deve saltare gli altri
    foreach ($passo in { Bilancia $g }, { Svuota-Ollama $g }, { Svuota-ComfyUI }, { Ferma-Contenitori }, { Rallenta-Fissi }, { Frena-Sfondo $g }, { Cambia-Piano }, { Controlla-Potenza }, { Chiudi-Programmi $g }, { Alleggerisci-Ram }, { Controlla-Disco $g }) {
        try { & $passo; Pubblica } catch { Scrivi "  errore in «$("$passo".Trim())»: $($_.Exception.Message)" }
    }
}

function Annota-Nere {
    if (-not $script:Chiusi) { return }
    $n = @([PlayHush.Chiusura]::Nascoste()); $si = @($n | Where-Object { $_[0] -ne '?' })
    if ($si) { Scrivi "  Nascoste $($si.Count) finestre nere comparse durante le chiusure: $(@($si | Select-Object -Unique) -join ', ')" }
    if ($si.Count -lt $n.Count) { Scrivi '  Un Terminale aperto durante le chiusure è rimasto aperto: ridotto a icona' }
}
function Controllo-Minuto($g, $uso) {
    $g.UltimoControllo = Get-Date
    $s = Stato-Scheda
    if ($s) { $g.Watt.Add($s.Watt); $g.Limite.Add($s.Limite); $g.Gradi.Add($s.Gradi); $g.Video.Add($s.UsataGB); $g.VideoTotale = $s.TotaleGB }
    $g.PiccoGB = [math]::Max($g.PiccoGB, (Memoria-Video-Gioco $g.Id))
    $libera = Ram-Libera; $g.Ram.Add($libera); Controlla-Ram $g $libera
    if ($uso[$g.Id] -ge 10) { $g.UltimoUso = Get-Date }
    if ($g.Modo -eq 'attiva') { Svuota-Ollama $g; Svuota-ComfyUI; Ferma-Contenitori; Frena-Sfondo $g; if ($script:InAttesa) { Chiudi-Programmi $g $script:InAttesa } }
}

# $true solo quando è davvero tutto a posto; altrimenti si riprova al giro dopo (Docker all'avvio ci mette un po')
function Ripristina {
    try { $foto = Foto-Processi; Adotta-Figli $foto; Adotta-Core $foto } catch { Scrivi "  programmi figli non controllati: $($_.Exception.Message)" }
    Rimetti-Core; Rimetti-Priorita; Rimetti-Piano; Riapri-Programmi
    $s = Leggi-Stato
    foreach ($c in @($s.contenitori)) {
        $null = Comando 'docker' "start $c" 60
        if ($Codice -ne 0) { return $false }
        Scrivi "  Docker: riacceso $c"
        $s.contenitori = @($s.contenitori | Where-Object { $_ -ne $c }); Salva-Stato $s
    }
    Remove-Item -LiteralPath $FileStato -ErrorAction SilentlyContinue
    Scrivi 'Ripristino completato'
    return $true
}

function Media($n) { if ($n.Count) { [math]::Round(($n | Measure-Object -Average).Average, 1) } else { '' } }
function Massimo($n) { if ($n.Count) { ($n | Measure-Object -Maximum).Maximum } else { '' } }
function Minimo($n) { if ($n.Count) { ($n | Measure-Object -Minimum).Minimum } else { '' } }

# Mette insieme i campioni: ognuno pesa per quanto è durato, così un menu non decide per tutta la partita
function Diagnosi($g) {
    $r = @{ Video = ''; Processore = ''; Veri = ''; Freno = '' }; $tot = ($g.Campioni | Measure-Object Ms -Sum).Sum
    if (-not $tot) { return $r }
    $r.Video = [math]::Round(($g.Campioni | ForEach-Object { $_.Video * $_.Ms } | Measure-Object -Sum).Sum / $tot)
    $r.Processore = [math]::Round(($g.Campioni | ForEach-Object { $_.Processore * $_.Ms } | Measure-Object -Sum).Sum / $tot)
    $v = @($g.Campioni | Where-Object Veri); $msV = ($v | Measure-Object Ms -Sum).Sum
    if ($msV -ge $tot * 0.5) { $r.Veri = [math]::Round(($v | ForEach-Object { $_.Veri * $_.Ms } | Measure-Object -Sum).Sum / $msV, 1) }
    $primo = $g.Campioni | Group-Object Freno | ForEach-Object { [pscustomobject]@{ Nome = $_.Name; Ms = ($_.Group | Measure-Object Ms -Sum).Sum } } | Sort-Object Ms -Descending | Select-Object -First 1
    $r.Freno = if ($g.VideoTotale -and (Massimo $g.Video) -ge $g.VideoTotale * 0.96) { 'memoria video' } elseif ($primo.Ms -ge $tot * 0.5) { $primo.Nome } else { 'misto' }
    return $r
}

# Freno in parole, con un solo consiglio
function Spiega-Freno($riga) {
    $e = { param($nome, $testo) [pscustomobject]@{ Nome = $nome; Testo = $testo } }
    # Dati che si contraddicono: scheda occupata ma con pochi watt, oppure scheda quasi ferma. Meglio «forse» e una prova che decide
    $prova = 'Per saperlo fermati in un punto affollato e passa a un DLSS più veloce: se gli FPS salgono bene frena la scheda video, se restano uguali no.'
    $w = Numero $riga.WattMedi; $lim = Numero $riga.LimiteWattMinimo; $occ = Numero $riga.OccupazioneVideo
    if ("$($riga.Freno)" -eq 'scheda video' -and $w -and $lim -and $w -lt $lim * 0.6) {
        # Con i fotogrammi generati l'occupazione misurata è alta anche quando la scheda aspetta: provato cambiando DLSS nello stesso punto, gli FPS non sono saliti
        $v = Numero $riga.FpsVeri; if ($v -and $v -lt (Numero $riga.FpsMedi) * 0.8) { return & $e 'Forse il processore' "La scheda video consuma poco e con i fotogrammi generati sembra più occupata di quanto sia. Riduci folla, traffico e distanza visiva. $prova" }
        return & $e 'Forse la scheda video' "Risulta occupata, ma consuma poco: potrebbe aspettare il processore. $prova"
    }
    if ("$($riga.Freno)" -eq 'processore' -and "$($riga.OccupazioneVideo)" -and $occ -lt 30) { return & $e 'Forse il processore' "La scheda video lavora pochissimo: può essere il processore, oppure un limite dentro il gioco. $prova" }
    switch -Wildcard ("$($riga.Freno)") {
        'scheda video'  { & $e 'La scheda video' 'È lei che decide gli FPS, com''è normale nei giochi pesanti. Per averne di più scegli un DLSS più veloce, per esempio da Qualità a Bilanciato.' }
        'processore'    { & $e 'Il processore' 'La scheda video aspetta, quindi abbassare DLSS o risoluzione aiuta poco. Riduci folla, traffico e distanza visiva. Se gli FPS restano sempre sullo stesso numero, è invece un limite dentro il gioco.' }
        'memoria video' { & $e 'La memoria video' 'È quasi piena, e quando finisce arrivano gli scatti. Abbassa di un gradino la qualità delle texture.' }
        'limite *'      { $p = "$($riga.Freno)".Split(' ', 3); & $e "Un limite a $($p[1]) FPS" $(if ($p[2] -eq 'dello schermo') { 'Gli FPS arrivano già al massimo dello schermo: puoi alzare la qualità.' } elseif ($p[2]) { "È impostato $(if ($p[2] -eq 'RivaTuner') { 'in RivaTuner' } else { $p[2] }). Se non lo vuoi, toglilo lì." } else { 'I tempi sono troppo regolari per essere un caso: cerca un limite di FPS nelle opzioni del gioco.' }) }
        'misto'         { & $e 'Nessun freno netto' 'Scheda video e processore si alternano: non c''è una sola impostazione da cambiare.' }
        default         { & $e '' '' }
    }
}

function Righe-Partita($r) {
    $n = { param($x) "$x" -replace '\.', ',' }
    if ("$($r.FpsMedi)") {
        $v = Numero $r.FpsVeri
        "FPS: $(& $n $r.FpsMedi) in media, $(& $n $r.Fps1Low) nell'1% più lento$(if ($v -and $v -lt (Numero $r.FpsMedi) * 0.8) { ". Quelli veri sono $(& $n $r.FpsVeri), gli altri li genera la scheda" })"
        "Scatti: $(& $n $r.ScattiAlMinuto) al minuto, il fotogramma peggiore è durato $(& $n $r.FotogrammaPeggioreMs) ms"
    } else { 'FPS non misurati' }
    if ("$($r.WattMedi)") { "Scheda video: $(if ("$($r.OccupazioneVideo)") { "occupata al $($r.OccupazioneVideo)%, " })$(& $n $r.WattMedi) W in media su $(& $n $r.LimiteWattMinimo), massimo $(& $n $r.GradiMassimi) °C" }
    if ("$($r.RamLiberaMinimaGB)") { "Memoria: video fino a $(& $n $r.MemoriaVideoMassimaGB) GB, RAM libera scesa a $(& $n $r.RamLiberaMinimaGB) GB$(if ("$($r.RamPiena)") { " ($($r.RamPiena))" })" }
    if ("$($r.Controller)") { "Controller: scollegato alle $($r.Controller). Di solito è la batteria, il segnale o lo spegnimento automatico" }
}

# Scrive tutto il file in un colpo solo: se salta la corrente resta quello di prima
function Riscrivi-Partite($righe) {
    $righe | Export-Csv -LiteralPath "$FilePartite.nuovo" -NoTypeInformation -Delimiter ';' -Encoding UTF8
    Move-Item -LiteralPath "$FilePartite.nuovo" $FilePartite -Force
}

# Orari in cui un controller si è scollegato. Vale per quelli USB o con ricevitore USB: gli altri Windows non li segna qui
function Segnato-Controller($vidPid) {
    foreach ($r in 'USB', 'HID') { if (Test-Path -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Enum\$r\$vidPid&IG_00") { return $true } }
    foreach ($r in 'HKCU:', 'HKLM:') {
        $k = Get-Item -LiteralPath "$r\SYSTEM\CurrentControlSet\Control\MediaProperties\PrivateProperties\Joystick\OEM\$vidPid" -ErrorAction SilentlyContinue
        if ($k -and "$($k.GetValue('OEMName'))" -match 'controller|gamepad|joystick|wheel') { return $true }
    }
    return $false
}
function Scollegamenti-Controller($dal) {
    $noti = @{}
    $ore = foreach ($e in Eventi-Scollegamento $dal | Sort-Object Ora) {
        if ($e.Dispositivo -notmatch 'VID_[0-9A-F]{4}&PID_[0-9A-F]{4}') { continue }
        $v = $Matches[0]; if (-not $noti.ContainsKey($v)) { $noti[$v] = Segnato-Controller $v }
        if ($noti[$v]) { $e.Ora.ToString('HH:mm') }
    }
    @($ore | Select-Object -Unique) -join ', '
}

function Finisci-Partita($g) {
    try { Chiudi-Misura $g } catch { Scrivi "  misura non chiusa: $($_.Exception.Message)" }
    $c = Conti-Fotogrammi $g.Ms.ToArray(); $d = Diagnosi $g
    $pad = try { Scollegamenti-Controller $g.Inizio } catch { Scrivi "  controller non controllato: $($_.Exception.Message)"; '' }
    $riga = [pscustomobject][ordered]@{
        Inizio = $g.Inizio.ToString('yyyy-MM-dd HH:mm'); Gioco = $g.Nome; Modo = $g.Modo; Minuti = [math]::Round(((Get-Date) - $g.Inizio).TotalMinutes, 1)
        FpsMedi = $c.Fps; Fps1Low = $c.Low1; FotogrammaPeggioreMs = $c.PeggioreMs; ScattiAlMinuto = $c.ScattiAlMinuto; FotogrammiMisurati = $g.Ms.Count
        WattMedi = Media $g.Watt; LimiteWattMinimo = Minimo $g.Limite; GradiMassimi = Massimo $g.Gradi
        MemoriaVideoMassimaGB = Massimo $g.Video; MemoriaVideoGiocoGB = $g.PiccoGB; RamLiberaMinimaGB = Minimo $g.Ram; Titolo = $g.Titolo; Presentazione = $g.Presentazione
        FpsVeri = $d.Veri; OccupazioneVideo = $d.Video; OccupazioneProcessore = $d.Processore; Freno = $d.Freno; RamPiena = $g.RamPiena; Controller = $pad; Nota = ''
    }
    Scrivi "  Rapporto di $($g.Titolo): $($riga.Minuti) minuti, $(if ($g.Modo -eq 'attiva') { 'con' } else { 'senza' }) interventi"
    foreach ($t in Righe-Partita $riga) { Scrivi "    $t" }
    $f = Spiega-Freno $riga; if ($f.Nome) { Scrivi "    Cosa frenava: $($f.Nome.ToLower()). $($f.Testo)" }
    # File di una versione precedente: si aggiungono una volta sola le colonne che mancano
    if (Test-Path -LiteralPath $FilePartite) {
        $testa = "$(Get-Content -LiteralPath $FilePartite -TotalCount 1 -Encoding UTF8)" -replace '"' -split ';'; $mancano = @($riga.PSObject.Properties.Name | Where-Object { $_ -notin $testa })
        if ($mancano) {
            $v = @(Import-Csv -LiteralPath $FilePartite -Delimiter ';' -Encoding UTF8)
            foreach ($x in $v) { foreach ($k in $mancano) { $x | Add-Member -NotePropertyName $k -NotePropertyValue $(if ($k -eq 'Titolo') { $x.Gioco } else { '' }) } }
            Riscrivi-Partite $v
        }
    }
    $riga | Export-Csv -LiteralPath $FilePartite -Append -NoTypeInformation -Delimiter ';' -Encoding UTF8
    try { Impara-Memoria $g } catch { Scrivi "  memoria del gioco non salvata: $($_.Exception.Message)" }
    if ($Cfg.notificaFine -and $c) { Notifica "$($g.Titolo): $($riga.Minuti) minuti, $(if ("$($riga.FpsVeri)" -and $riga.FpsVeri -lt $c.Fps * 0.8) { "$($riga.FpsVeri) FPS veri, $($c.Fps) con quelli generati" } else { "$($c.Fps) FPS medi" })$(if ($f.Nome) { ". Cosa frenava: $($f.Nome.ToLower())" })$(if ($pad) { ". Controller scollegato alle $pad" })$(if (@((Leggi-Stato).programmi).Count) { ". Tra $($Cfg.attesaRipristino) secondi riapro i programmi chiusi" })" }
}

# ---------- Confronto tra partite ----------

function Numero($t) { $n = 0.0; if ([double]::TryParse(("$t" -replace ',', '.'), 'Float', [cultureinfo]::InvariantCulture, [ref]$n)) { $n } }
function Mediana($n) { $o = @($n | Sort-Object); if (-not $o.Count) { return $null }; $m = [int][math]::Floor($o.Count / 2); if ($o.Count % 2) { $o[$m] } else { ($o[$m - 1] + $o[$m]) / 2 } }

# Confronto con e senza interventi, gioco per gioco. Prudente apposta: dà un esito solo con almeno 3 partite
# per parte, e solo se la peggiore di un gruppo batte la migliore dell'altro. In tutti gli altri casi lo dice.
function Confronta-Partite($partite) {
    foreach ($g in ($partite | Where-Object { (Numero $_.Minuti) -ge 5 -and $null -ne (Numero $_.Fps1Low) } | Group-Object Gioco)) {
        $con = @($g.Group | Where-Object Modo -eq 'attiva' | ForEach-Object { Numero $_.Fps1Low })
        $senza = @($g.Group | Where-Object Modo -eq 'osserva' | ForEach-Object { Numero $_.Fps1Low })
        $diff = if ($con.Count -and $senza.Count) { [math]::Round(100 * ((Mediana $con) / (Mediana $senza) - 1), 1) }
        $esito = if ($con.Count -lt 3 -or $senza.Count -lt 3) { "servono 3 partite per parte (ora $($con.Count) con e $($senza.Count) senza)" }
        elseif (($con | Measure-Object -Minimum).Minimum -gt ($senza | Measure-Object -Maximum).Maximum) { 'meglio in tutte le partite' }
        elseif (($con | Measure-Object -Maximum).Maximum -lt ($senza | Measure-Object -Minimum).Minimum) { 'peggio in tutte le partite' }
        else { 'nessuna differenza chiara' }
        [pscustomobject]@{ Gioco = $g.Name; Titolo = $(if ($g.Group[-1].Titolo) { $g.Group[-1].Titolo } else { $g.Name }); Con = Mediana $con; Senza = Mediana $senza; Differenza = $diff; Esito = $esito }
    }
}

# Prima e dopo un cambiamento scritto da chi gioca. La nota vale da quella partita in poi, fino alla nota successiva.
function Prima-Dopo($partite, $i) {
    $ora = $partite[$i]; $note = $false
    $stesse = @(for ($k = 0; $k -le $i; $k++) { $p = $partite[$k]; if ($p.Gioco -eq $ora.Gioco -and $p.Modo -eq $ora.Modo) { if ($p.Nota) { $note = $true }; $p } })
    if (-not $note) { return '' }
    $da = -1; $prima0 = 0
    for ($k = $stesse.Count - 1; $k -ge 0; $k--) { if ("$($stesse[$k].Nota)") { if ($da -lt 0) { $da = $k } else { $prima0 = $k; break } } }
    $buone = { param($l) @($l | Where-Object { (Numero $_.Minuti) -ge 5 -and (Numero $_.Fps1Low) }) }
    $a = @(if ($da -gt 0) { & $buone $stesse[$prima0..($da - 1)] }); $b = @(& $buone $stesse[$da..($stesse.Count - 1)]); $nota = $stesse[$da].Nota
    if (-not $a) { return "«$nota»: manca una partita di prima con cui confrontare." }
    if (-not $b) { return "«$nota»: serve una partita di almeno 5 minuti per confrontare." }
    # Gli FPS veri solo se ci sono da tutte e due le parti: altrimenti si confronterebbero fotogrammi generati e no
    $campo = if (@($a + $b | Where-Object { -not (Numero $_.FpsVeri) }).Count) { 'FpsMedi' } else { 'FpsVeri' }
    $esito = foreach ($m in $campo, 'Fps1Low') {
        $x = @($a | ForEach-Object { Numero $_.$m }); $y = @($b | ForEach-Object { Numero $_.$m }); $d = 100 * ((Mediana $y) / (Mediana $x) - 1)
        $sx = $x | Measure-Object -Minimum -Maximum; $sy = $y | Measure-Object -Minimum -Maximum; $poche = $x.Count -lt 2 -or $y.Count -lt 2
        [pscustomobject]@{ Da = [math]::Round((Mediana $x)); A = [math]::Round((Mediana $y)); Segno = [math]::Sign($d); Poche = $poche; Chiaro = $(if ($poche) { [math]::Abs($d) -ge 10 } else { [math]::Abs($d) -ge 3 -and ($sy.Minimum -gt $sx.Maximum -or $sy.Maximum -lt $sx.Minimum) }) }
    }
    $segni = @($esito | Where-Object Chiaro | ForEach-Object Segno | Select-Object -Unique)
    $dice = if (-not $segni) { 'differenza troppo piccola per dire che serve' } elseif ($segni.Count -gt 1) { 'da una parte meglio e dall''altra peggio' } else { "$(if ($esito[0].Poche) { 'sembra ' })$(if ($segni[0] -gt 0) { 'meglio' } else { 'peggio' })$(if ($esito[0].Poche) { ', ma serve almeno un''altra partita per parte' })" }
    "«$nota»: $dice. FPS da $($esito[0].Da) a $($esito[0].A), 1% più lento da $($esito[1].Da) a $($esito[1].A)."
}

# Chiave = inizio|gioco. Il testo finisce in un file che si apre con Excel: niente a capo e niente formule.
function Scrivi-Nota($chiave, $testo) {
    $t = ("$testo" -replace '\s+', ' ').Trim() -replace '^[=+\-@\s]+'; if ($t.Length -gt 120) { $t = $t.Substring(0, 120) }
    $v = @(Import-Csv -LiteralPath $FilePartite -Delimiter ';' -Encoding UTF8); $x = @($v | Where-Object { "$($_.Inizio)|$($_.Gioco)" -eq $chiave })[-1]
    if (-not $x) { throw 'partita non trovata' }
    # Un file della versione precedente non ha ancora la colonna: Export-Csv segue le colonne della prima riga
    foreach ($r in $v) { if (-not $r.PSObject.Properties['Nota']) { $r | Add-Member -NotePropertyName Nota -NotePropertyValue '' } }
    $x.Nota = $t; Riscrivi-Partite $v
}

# ---------- Dischi USB: sola lettura ----------

function Dischi-Usb {
    $ns = 'root/Microsoft/Windows/Storage'; $usb = @{}
    foreach ($d in Get-CimInstance -Namespace $ns -ClassName MSFT_Disk -Filter 'BusType=7' -ErrorAction SilentlyContinue) { $usb[[int]$d.Number] = "$($d.FriendlyName)".Trim() }
    if (-not $usb.Count) { return }
    foreach ($p in Get-CimInstance -Namespace $ns -ClassName MSFT_Partition -ErrorAction SilentlyContinue) {
        if ([int][char]$p.DriveLetter -and $usb.ContainsKey([int]$p.DiskNumber)) { [pscustomobject]@{ Lettera = "$($p.DriveLetter)"; Numero = [int]$p.DiskNumber; Nome = $usb[[int]$p.DiskNumber] } }
    }
}
function Disco-Con-Giochi($l) {
    if (@($script:Cartelle | Where-Object { $_ -like "${l}:*" }).Count) { return $true }
    foreach ($c in 'XboxGames', 'SteamLibrary\steamapps', 'Steam\steamapps', 'Program Files (x86)\Steam\steamapps') { if (Test-Path -LiteralPath "${l}:\$c") { return $true } }
    return $false
}

# Il collegamento USB a cui è attaccato un disco: è con questo nome che Windows ne annota gli scollegamenti
function Collegamento-Usb($numero) {
    $d = Get-CimInstance Win32_DiskDrive -Filter "Index=$numero" -ErrorAction Stop
    $e = Get-CimInstance Win32_PnPEntity -Filter "DeviceID='$($d.PNPDeviceID.Replace('\', '\\'))'" -ErrorAction Stop
    "$((Invoke-CimMethod -InputObject $e -MethodName GetDeviceProperties -Arguments @{ devicePropertyKeys = [string[]]@('DEVPKEY_Device_Parent') } -ErrorAction Stop).deviceProperties[0].Data)"
}
# Dispositivi spariti senza «Rimozione sicura»
function Eventi-Scollegamento($dal) {
    Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-Kernel-PnP/Device Management'; Id = 1010; StartTime = $dal } -ErrorAction SilentlyContinue | ForEach-Object { [pscustomobject]@{ Ora = $_.TimeCreated; Dispositivo = "$($_.Properties[0].Value)" } }
}
# Letture o scritture non riuscite
function Eventi-Disco($dal) {
    Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'disk'; Id = 7, 11, 51, 153, 154; StartTime = $dal } -ErrorAction SilentlyContinue | ForEach-Object { if ("$($_.Properties[0].Value)" -match 'Harddisk(\d+)') { [pscustomobject]@{ Ora = $_.TimeCreated; Numero = [int]$Matches[1] } } }
}
function Problemi-Dischi($dischi) {
    $dal = (Get-Date).AddDays(-7); $acceso = (Get-CimInstance Win32_OperatingSystem -Property LastBootUpTime).LastBootUpTime
    $via = @(Eventi-Scollegamento $dal); $err = @(Eventi-Disco $(if ($acceso -gt $dal) { $acceso } else { $dal }))   # il numero di un disco vale solo fino al riavvio
    foreach ($d in $dischi) {
        $nome = try { Collegamento-Usb $d.Numero } catch { '' }
        $v = @($via | Where-Object { $nome -and $_.Dispositivo -eq $nome }); $r = @($err | Where-Object { $_.Numero -eq $d.Numero })
        [pscustomobject]@{ Lettera = $d.Lettera; Nome = $d.Nome; Scollegamenti = $v.Count; Errori = $r.Count; Ultimo = (@($v) + @($r) | Sort-Object Ora | Select-Object -Last 1).Ora }
    }
}
function Testo-Disco($d) {
    $volte = if ($d.Scollegamenti -eq 1) { 'una volta' } else { "$($d.Scollegamenti) volte" }; $errori = if ($d.Errori -eq 1) { 'un errore' } else { "$($d.Errori) errori" }
    $cosa = if ($d.Scollegamenti -and $d.Errori) { "si è scollegato $volte e ha dato $errori" } elseif ($d.Errori) { "ha dato $errori" } else { "si è scollegato $volte" }
    "$($d.Nome) ($($d.Lettera):) $cosa negli ultimi 7 giorni, l'ultima volta il $($d.Ultimo.ToString('dd/MM')) alle $($d.Ultimo.ToString('HH:mm')). Se non l'hai staccato tu, prova un'altra porta USB e un altro cavo: un gioco installato qui può bloccarsi."
}

# A inizio partita: il gioco sta su un disco USB che ha dato problemi? Una sola notifica per ogni nuovo problema.
$script:DischiAvvisati = @{}
function Controlla-Disco($g) {
    if ($g.Percorso -notmatch '^([A-Za-z]):') { return }
    $l = $Matches[1]; $d = @(Dischi-Usb | Where-Object Lettera -eq $l); if (-not $d) { return }
    $p = @(Problemi-Dischi $d)[0]
    if (-not $p.Scollegamenti -and -not $p.Errori) { Segna 'disco' "Il gioco è sul disco USB ${l}: nessun problema negli ultimi 7 giorni"; return }
    $testo = Testo-Disco $p; Segna 'disco' $testo 'attenzione'
    if ($script:DischiAvvisati[$l] -ne "$($p.Ultimo)") { $script:DischiAvvisati[$l] = "$($p.Ultimo)"; Avvisa "Il gioco è su un disco USB. $testo" }
}

# ---------- Schermo e scheda NVIDIA ----------

# Impostazioni globali del Pannello NVIDIA: @{ codice = valore }. Mancano quelle mai cambiate. $null senza driver NVIDIA.
function Leggi-Nvidia {
    if (-not ('PlayHush.Nvidia' -as [type])) { return $null }
    try { $r = [PlayHush.Nvidia]::Impostazioni() } catch { return $null }
    if (-not $r) { return $null }
    $h = @{}; foreach ($k in $r.Keys) { $h[[int]$k] = [int]$r[$k] }; return $h
}
function Valore-Nv($nv, $id, $base = 0) { if ($nv -and $nv.ContainsKey($id)) { $nv[$id] } else { $base } }
$NvVSync = 0x00A879CF; $NvLimite = 0x10835002; $NvPotenza = 0x1057EB71; $NvLatenza = 0x007BA09E; $NvTexture = 0x00CE2691; $NvCache = 0x00AC8497; $NvModello = 0x10E41DF3; $NvModelloSi = 0x10E41E01; $NvDlss = 0x10AFB768; $NvGsync = 0x1194F158; $NvVrr = 0x1094F1F7
$VSyncNo = 0x08416747; $VSyncSi = 0x47814940; $NvUltra = 0x10835000, 0x0005F543
# 0 = spento, 1 = solo a schermo intero, 2 = anche in finestra
function Modo-Gsync($nv) { if (Valore-Nv $nv $NvGsync) { Valore-Nv $nv $NvVrr } else { 0 } }

# MPO: permette ai giochi in finestra senza bordi di arrivare allo schermo senza passare dal compositore
function Mpo-Spento {
    (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -ErrorAction SilentlyContinue).DisableOverlays -eq 1 -or (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm' -ErrorAction SilentlyContinue).OverlayTestMode -eq 5
}
function Limite-RivaTuner {
    if (-not (Get-Process RTSS -ErrorAction SilentlyContinue)) { return 0 }
    foreach ($c in Cartelle-RivaTuner) {
        if (-not (Test-Path -LiteralPath "$c\Profiles\Global")) { continue }
        $f = Sezione-Ini ([IO.File]::ReadAllText("$c\Profiles\Global")) 'Framerate'; $n = Numero $f.Limit; $d = Numero $f.LimitDenominator
        if ($n) { return [math]::Round($n / $(if ($d) { $d } else { 1 })) }
        return 0
    }
    return 0
}

function Avvisi-Schermo($hz, $nv, $mpoSpento, $rivaTuner, $ultima) {
    $e = { param($nome, $esito, $testo, $apri = '') [pscustomobject]@{ Nome = $nome; Esito = $esito; Testo = $testo; Apri = $apri; Obiettivo = '' } }
    $gsync = Modo-Gsync $nv; $dati = 0; $composto = $gsync -eq 1 -and $ultima -and $ultima.Presentazione -like 'Composed*' -and $ultima.Presentazione -notlike '*Independent*'
    if ($composto) {
        & $e 'G-Sync' 'attenzione' "È attivo solo a schermo intero, ma nell'ultima partita ($($ultima.Titolo)) le immagini passavano dal compositore di Windows: probabilmente G-Sync non lavorava. Prova lo schermo intero esclusivo nel gioco$(if ($mpoSpento) { ', oppure riattiva MPO, che su questo PC è spento' })." 'ms-settings:display-advancedgraphics-default'; $dati++
    } elseif ($gsync -eq 1 -and $mpoSpento) {
        & $e 'MPO' 'info' 'È spento: di solito si fa contro lo sfarfallio. Però i giochi in finestra senza bordi passano dal compositore di Windows, e lì G-Sync impostato «solo a schermo intero» non lavora.'; $dati++
    }
    if ($gsync -and (Valore-Nv $nv $NvVSync) -eq $VSyncNo) { & $e 'V-Sync con G-Sync' 'info' 'Nel Pannello NVIDIA V-Sync è disattivata. Va bene se cerchi la risposta più rapida. Se vedi righe orizzontali, attivala lì e lasciala spenta nei giochi.'; $dati++ }
    $l = @(Limiti-Fps $nv $rivaTuner)[0]
    if ($l -and $hz -and $l.Fps -lt $hz * 0.75) {
        & $e 'Limite di FPS' 'attenzione' "$(if ($l.Dove -eq 'RivaTuner') { 'RivaTuner ferma' } else { 'Il Pannello NVIDIA ferma' }) i giochi a $($l.Fps) FPS, ma lo schermo arriva a $hz Hz. Se l'hai scelto tu, per esempio per tenerli costanti, va bene così. Altrimenti stai perdendo fluidità."; $dati++
    }
    if (-not $dati -and $hz) { & $e 'Schermo e limiti di FPS' 'ok' $(if ($l) { "Limite a $($l.Fps) FPS, adatto a $hz Hz." } else { 'Nessun limite di FPS nascosto.' }) }
}

# Durante la partita: G-Sync solo a schermo intero e immagini che passano dal compositore non vanno d'accordo
function Controlla-Presentazione($g) {
    if (-not $g.Presentazione -or (Modo-Gsync (Leggi-Nvidia)) -ne 1) { return }
    if ($g.Presentazione -like 'Composed*' -and $g.Presentazione -notlike '*Independent*') {
        if (-not $script:Fatto.schermo -or $script:Fatto.schermo.Esito -ne 'attenzione') { Scrivi "  Schermo: G-Sync è attivo solo a schermo intero, ma il gioco passa dal compositore ($($g.Presentazione))" }
        Segna 'schermo' 'Il gioco passa dal compositore di Windows: probabilmente G-Sync non lavora. Prova lo schermo intero esclusivo.' 'attenzione'
    } else { Segna 'schermo' 'Le immagini arrivano dirette allo schermo' }
}

# Consigli per tre obiettivi. Non cambiano niente: dicono com'è, come converrebbe e perché.
# Firma = cosa scriverebbe «Applica»: "codice:adesso:dopo;..." ("-" se la voce manca). Vuota se va già bene o se la scelta resta a chi gioca (DLSS).
function Consigli-Nvidia($nv, $hz) {
    $gsync = [bool](Modo-Gsync $nv); $sotto = if ($hz) { [int][math]::Floor($hz - $hz * $hz / 3600) } else { 0 }   # 144 -> 138, 240 -> 224
    $nomeVSync = @{ $VSyncNo = 'disattivata'; $VSyncSi = 'attivata'; 0x60925292 = 'la decide il gioco'; 0x18888888 = 'rapida' }
    $nomeTexture = @{ -10 = 'alta qualità'; 0 = 'qualità'; 10 = 'prestazioni'; 20 = 'prestazioni elevate' }
    $nomeDlss = @{ 0 = 'prestazioni'; 1 = 'bilanciato'; 2 = 'qualità'; 3 = 'lo scegli nel gioco'; 4 = 'DLAA'; 5 = 'prestazioni ultra' }
    $dice = { param($t, $x) if ($t.ContainsKey([int]$x)) { $t[[int]$x] } else { 'valore particolare' } }
    $vs = Valore-Nv $nv $NvVSync 0x60925292; $lim = (Valore-Nv $nv $NvLimite) -band 0x3FF; $pot = Valore-Nv $nv $NvPotenza 5; $lat = Valore-Nv $nv $NvLatenza; $tex = Valore-Nv $nv $NvTexture; $cache = Valore-Nv $nv $NvCache -1
    $mod = if (Valore-Nv $nv $NvModelloSi) { Valore-Nv $nv $NvModello } else { 0 }; $dlss = Valore-Nv $nv $NvDlss 3
    # La bassa latenza sta in più voci: quella «Ultra» ne aggiunge due, che si spengono solo se ci sono
    $senzaLatenza = @{ $NvLatenza = 0 }; foreach ($k in $NvUltra) { if ($nv -and $nv.ContainsKey($k)) { $senzaLatenza[$k] = 0 } }
    foreach ($o in 'fps', 'equilibrato', 'qualita') {
        $r = { param($nome, $ora, $giusto, $consiglio, $perche, $scrivi, $dopo = $consiglio) [pscustomobject]@{ Ora = $ora; Dopo = $dopo; Firma = $(if (-not $giusto -and $scrivi) { @($scrivi.Keys | Sort-Object | ForEach-Object { "$($_):$(Valore-Nv $nv $_ '-'):$($scrivi[$_])" }) -join ';' } else { '' }); Nome = $nome; Esito = $(if ($giusto) { 'ok' } else { 'info' }); Testo = "Ora: $ora. $(if ($giusto) { 'Va bene così.' } else { "Consigliato: $consiglio." })`n$perche"; Apri = ''; Obiettivo = $o } }
        $max = $o -eq 'fps'
        if ($max) { & $r 'Sincronizzazione verticale' (& $dice $nomeVSync $vs) ($vs -eq $VSyncNo) 'disattivata' 'Nessun fotogramma aspetta lo schermo. In cambio puoi vedere righe orizzontali.' @{ $NvVSync = $VSyncNo } }
        elseif ($gsync) { & $r 'Sincronizzazione verticale' (& $dice $nomeVSync $vs) ($vs -eq $VSyncSi) 'attivata qui e spenta nei giochi' 'Insieme a G-Sync toglie le righe orizzontali anche quando gli FPS oscillano.' @{ $NvVSync = $VSyncSi } 'attivata' }
        else { & $r 'Sincronizzazione verticale' (& $dice $nomeVSync $vs) ($vs -eq 0x60925292) 'la decide il gioco' 'Senza G-Sync conviene scegliere gioco per gioco.' @{ $NvVSync = 0x60925292 } }
        if ($max -or -not $gsync) { & $r 'Frequenza fotogrammi massima' $(if ($lim) { "$lim FPS" } else { 'nessun limite' }) (-not $lim) 'nessun limite' 'Un limite qui vale per tutti i giochi.' @{ $NvLimite = 0 } }
        elseif ($sotto) { & $r 'Frequenza fotogrammi massima' $(if ($lim) { "$lim FPS" } else { 'nessun limite' }) ($lim -ge $sotto - 6 -and $lim -le $hz - 2) "circa $sotto FPS" "Poco sotto i $hz Hz dello schermo, così G-Sync lavora sempre. Se lo schermo sfarfalla nelle scene scure, conta che gli FPS restino costanti." @{ $NvLimite = $sotto } "$sotto FPS" }
        & $r 'Filtro texture, qualità' (& $dice $nomeTexture $tex) $(if ($max) { $tex -eq 20 } elseif ($o -eq 'qualita') { $tex -eq -10 } else { $tex -eq 0 }) $(if ($max) { 'prestazioni elevate' } elseif ($o -eq 'qualita') { 'alta qualità' } else { 'qualità' }) 'Sulle schede recenti la differenza di FPS è piccola.' @{ $NvTexture = $(if ($max) { 20 } elseif ($o -eq 'qualita') { -10 } else { 0 }) }
        & $r 'Modalità bassa latenza' $(if ($lat -eq 1) { 'attivata' } elseif ($lat) { "$lat fotogrammi" } else { 'disattivata' }) (-not $lat) 'disattivata' 'Se il gioco ha NVIDIA Reflex usa quello, che lavora meglio. Senza Reflex puoi provarla nel singolo gioco.' $senzaLatenza
        & $r 'Gestione dell''alimentazione' $(if ($pot -eq 1) { 'prestazioni massime' } else { 'normale' }) ($pot -ne 1) 'normale' 'La scheda sale da sola quando serve. «Prestazioni massime» consuma di più anche a riposo.' @{ $NvPotenza = 5 }
        & $r 'Cache degli shader' $(if ($cache -eq -1) { 'predefinita' } elseif ($cache -eq 0) { 'spenta' } elseif ($cache -ge 1024) { "$([math]::Round($cache / 1024)) GB" } else { "$cache MB" }) ($cache -eq -1 -or $cache -ge 10240) 'predefinita, oppure almeno 10 GB' 'Se è troppo piccola gli shader si ricreano, e il gioco va a scatti.' @{ $NvCache = 10240 } '10 GB'
        & $r 'Modello DLSS' $(if ($mod -eq 0x00FFFFFF) { 'quello scelto da NVIDIA' } elseif ($mod -ge 1 -and $mod -le 26) { "modello $([char](64 + $mod))" } elseif ($mod) { 'valore particolare' } else { 'lo decide il gioco' }) ($mod -eq 0x00FFFFFF) 'la voce «Consigliato» dell''app NVIDIA' 'Sceglie il modello adatto a ogni modalità DLSS, anche nei giochi che ne usano uno vecchio.'
        $meta = if ($max) { 'Prestazioni, o Prestazioni ultra in 4K' } elseif ($o -eq 'qualita') { 'DLAA, o Qualità se gli FPS non bastano' } else { 'Qualità, poi Bilanciato se gli FPS non bastano' }
        & $r 'DLSS nei giochi' (& $dice $nomeDlss $dlss) $false $meta 'È la voce che cambia di più gli FPS: si sceglie nel menu grafico di ogni gioco.'
    }
}

# ---------- Applicare i consigli NVIDIA e tornare indietro ----------
# Si parte solo da un ordine confermato nella finestra. I valori di prima vanno su disco prima di toccare il driver, e ci restano finché non si torna indietro.

function Scrivi-Nvidia($codici, $valori) { [PlayHush.Nvidia]::Scrivi([int[]]$codici, [string[]]$valori) }
function Prima-Nvidia {
    if (-not (Test-Path -LiteralPath $FileNvidia)) { return }
    $j = Get-Content -LiteralPath $FileNvidia -Raw -Encoding UTF8 | ConvertFrom-Json; $j.voci
}
function Salva-PrimaNvidia($voci) {
    if (-not @($voci).Count) { Remove-Item -LiteralPath $FileNvidia -ErrorAction SilentlyContinue; return }
    [IO.File]::WriteAllText("$FileNvidia.nuovo", (@{ voci = @($voci) } | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding $false)); Move-Item -LiteralPath "$FileNvidia.nuovo" $FileNvidia -Force
}
# Cosa cambierebbe tornando indietro. Le voci già com'erano non compaiono.
function Ritorno-Nvidia($nv) {
    if (-not $nv) { return }
    foreach ($v in @(Prima-Nvidia)) {
        $adesso = @($v.codici | ForEach-Object { "$(Valore-Nv $nv $_.codice '-')" }); if (($adesso -join ';') -eq (@($v.codici.era) -join ';')) { continue }
        $i = 0; $firma = @(foreach ($c in $v.codici) { "$($c.codice):$($adesso[$i]):$($c.era)"; $i++ }) -join ';'
        [pscustomobject]@{ Nome = $v.nome; Esito = 'info'; Testo = ''; Apri = ''; Obiettivo = 'indietro'; Ora = $(if (($adesso -join ';') -eq (@($v.codici.messo) -join ';')) { $v.messo } else { 'cambiata a mano' }); Dopo = $v.era; Firma = $firma }
    }
}
# $scelta = fps, equilibrato, qualita o indietro. $attesa = le firme mostrate nella finestra: se nel frattempo qualcosa è cambiato, non si scrive niente.
function Cambia-Nvidia($scelta, $attesa) {
    if ($script:gioco) { throw 'Chiudi prima il gioco: le impostazioni NVIDIA si leggono all''avvio.' }
    $nv = Leggi-Nvidia; if (-not $nv) { throw 'Il driver NVIDIA non risponde.' }
    $voci = @(if ($scelta -eq 'indietro') { Ritorno-Nvidia $nv } else { Consigli-Nvidia $nv (Hz-Schermo) | Where-Object { $_.Obiettivo -eq $scelta -and $_.Firma } })
    if (-not $voci.Count -or (@($voci.Firma) -join '|') -ne $attesa) { throw 'Le impostazioni sono cambiate nel frattempo. Riguarda l''elenco e riprova.' }
    $tocchi = @($voci.Firma -split ';' | ForEach-Object { $p = $_.Split(':'); [pscustomobject]@{ codice = [int]$p[0]; era = $p[1]; messo = $p[2] } })
    $copia = @(Prima-Nvidia)
    if ($scelta -ne 'indietro') {
        $nuove = foreach ($v in $voci) {
            $gia = $copia | Where-Object nome -eq $v.Nome | Select-Object -First 1; $era = $v.Ora
            $codici = @(foreach ($p in $v.Firma.Split(';')) {
                $c, $da, $a = $p.Split(':'); $prima = $gia.codici | Where-Object { "$($_.codice)" -eq $c }
                # Il valore da ricordare è quello di prima del nostro primo intervento, a meno che poi non sia stato cambiato a mano
                if ($prima -and "$($prima.messo)" -eq $da) { $da = $prima.era; $era = $gia.era }
                @{ codice = [int]$c; era = "$da"; messo = "$a" }
            })
            [pscustomobject]@{ nome = $v.Nome; era = $era; messo = $v.Dopo; codici = $codici }
        }
        Salva-PrimaNvidia (@($copia | Where-Object { $_.nome -notin $voci.Nome }) + @($nuove))
    }
    $e = Scrivi-Nvidia $tocchi.codice @($tocchi.messo | ForEach-Object { if ($_ -eq '-') { '' } else { $_ } })
    if ($e) { if ($scelta -ne 'indietro') { Salva-PrimaNvidia $copia }; throw "Il driver ha rifiutato la modifica (codice $e). Non è cambiato niente." }
    $dopo = Leggi-Nvidia; $male = @($tocchi | Where-Object { "$(Valore-Nv $dopo $_.codice '-')" -ne $_.messo })
    if ($male.Count) { throw 'Il driver non ha tenuto tutte le modifiche. Premi Ricontrolla per vedere com''è adesso.' }
    if ($scelta -eq 'indietro') { Salva-PrimaNvidia @() }
    foreach ($v in $voci) { Scrivi "NVIDIA: $($v.Nome), da $($v.Ora) a $($v.Dopo)" }
    $n = if ($voci.Count -eq 1) { 'una voce' } else { "$($voci.Count) voci" }
    if ($scelta -eq 'indietro') { "Fatto: $n come prima. Vale dal prossimo avvio dei giochi." } else { "Fatto: $n cambiate e ricontrollate. Vale dal prossimo avvio dei giochi.".Replace('una voce cambiate e ricontrollate', 'una voce cambiata e ricontrollata') }
}

# ---------- Controllo del PC: sola lettura ----------

function Schermo-Principale { Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Where-Object { $_.CurrentRefreshRate -gt 1 -and $_.MaxRefreshRate -gt 1 } | Sort-Object CurrentHorizontalResolution -Descending | Select-Object -First 1 }
function Hz-Schermo { [int](Schermo-Principale).CurrentRefreshRate }

function Controlli-PC {
    $e = { param($nome, $esito, $testo, $apri = '') [pscustomobject]@{ Nome = $nome; Esito = $esito; Testo = $testo; Apri = $apri; Obiettivo = '' } }
    $s = Stato-Scheda
    $v = Schermo-Principale
    if ($v) {
        if ($v.CurrentRefreshRate -lt $v.MaxRefreshRate - 2) { & $e 'Frequenza dello schermo' 'attenzione' "È a $($v.CurrentRefreshRate) Hz ma può arrivare a $($v.MaxRefreshRate): stai perdendo fluidità." 'ms-settings:display-advanced' }
        else { & $e 'Frequenza dello schermo' 'ok' "$($v.CurrentRefreshRate) Hz, il massimo per questa risoluzione." }
    }
    $hz = if ($v) { [int]$v.CurrentRefreshRate } else { 0 }; $nv = Leggi-Nvidia
    $ultima = if (Test-Path -LiteralPath $FilePartite) { Import-Csv -LiteralPath $FilePartite -Delimiter ';' -Encoding UTF8 | Where-Object { $_.Presentazione } | Select-Object -Last 1 }
    Avvisi-Schermo $hz $nv (Mpo-Spento) (Limite-RivaTuner) $ultima
    if ($s) {
        $m = Watt-Minimi $s; $p = Stato-Profilo $s; $questa = if ($s.Bus) { "-i $($s.Bus) " }
        & $e 'Potenza della scheda video' $(if ($s.Limite -ge $m) { 'ok' } else { 'attenzione' }) "Limite $($s.Limite) W, valore di fabbrica $($s.LimiteFabbrica) W."
        & $e 'Profilo di MSI Afterburner' $(if (-not $p.Numero) { 'info' } elseif ($p.Attivo) { 'ok' } else { 'attenzione' }) $(if ($p.Numero) { "$($p.Testo)." } else { 'Se ne usi uno, sceglilo nelle Impostazioni: verrà controllato a ogni partita.' })
        $q = "$(Comando 'nvidia-smi' "$questa--query-gpu=pcie.link.width.current,pcie.link.width.max --format=csv,noheader,nounits" | Select-Object -First 1)".Split(',')
        if ($q.Count -eq 2) { if ([int]$q[0] -lt [int]$q[1]) { & $e 'Collegamento PCIe' 'attenzione' "La scheda usa $([int]$q[0]) linee su $([int]$q[1]): controlla che sia ben inserita nello slot principale." } else { & $e 'Collegamento PCIe' 'ok' "La scheda usa tutte le $([int]$q[1]) linee." } }
        $bar = [regex]::Match("$(Comando 'nvidia-smi' "$questa-q -d MEMORY")", 'BAR1 Memory Usage\s+Total\s+:\s+(\d+)')
        if ($bar.Success) { if ([int]$bar.Groups[1].Value / 1024 -ge $s.TotaleGB * 0.9) { & $e 'Resizable BAR' 'ok' 'Attivo: il processore vede tutta la memoria video.' } else { & $e 'Resizable BAR' 'attenzione' 'Non attivo: si abilita dal BIOS (Above 4G Decoding e Resizable BAR).' } }
    }
    $r = @(Get-CimInstance Win32_PhysicalMemory -ErrorAction SilentlyContinue)
    if ($r) {
        if ($r[0].ConfiguredClockSpeed -lt $r[0].Speed) { & $e 'Memoria RAM' 'attenzione' "Va a $($r[0].ConfiguredClockSpeed) MT/s ma può arrivare a $($r[0].Speed): attiva EXPO o XMP nel BIOS." }
        elseif ($r.Count -eq 1) { & $e 'Memoria RAM' 'attenzione' 'Un solo modulo: con due moduli uguali molti giochi vanno meglio.' }
        else { & $e 'Memoria RAM' 'ok' "$($r.Count) moduli a $($r[0].ConfiguredClockSpeed) MT/s." }
    }
    $gm = (Get-ItemProperty 'HKCU:\Software\Microsoft\GameBar' -ErrorAction SilentlyContinue).AutoGameModeEnabled
    if ($gm -eq 0) { & $e 'Modalità gioco di Windows' 'attenzione' 'Spenta: conviene tenerla accesa.' 'ms-settings:gaming-gamemode' } else { & $e 'Modalità gioco di Windows' 'ok' 'Accesa.' }
    if ((Piano-Attivo) -eq 'a1841308-3541-4fab-bc81-f71556f20b4a') { & $e 'Piano energetico' 'attenzione' 'È su Risparmio energia: frena il processore.' 'ms-settings:powersleep' } else { & $e 'Piano energetico' 'ok' 'Non limita le prestazioni.' }
    $pieni = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue | Where-Object { $_.Size -and $_.FreeSpace / $_.Size -lt 0.08 })
    if ($pieni) { & $e 'Spazio sui dischi' 'attenzione' "Quasi pieni: $(($pieni | ForEach-Object { "$($_.DeviceID) $([math]::Round($_.FreeSpace / 1GB)) GB liberi" }) -join ', ')." 'ms-settings:storagesense' } else { & $e 'Spazio sui dischi' 'ok' 'Nessun disco quasi pieno.' }
    $usb = @(Dischi-Usb | Where-Object { Disco-Con-Giochi $_.Lettera })
    if ($usb) {
        $male = @(Problemi-Dischi $usb | Where-Object { $_.Scollegamenti -or $_.Errori })
        if ($male) { & $e 'Dischi USB con giochi' 'attenzione' (($male | ForEach-Object { Testo-Disco $_ }) -join "`n") } else { & $e 'Dischi USB con giochi' 'ok' "$(($usb | ForEach-Object { "$($_.Lettera):" }) -join ', ') nessuno scollegamento e nessun errore negli ultimi 7 giorni." }
    }
    $permesso = if ('PlayHush.Permessi' -as [type]) { [PlayHush.Permessi]::StatoFps() } else { 0 }
    if (-not $script:PresentMon) { & $e 'Misura degli FPS' 'info' 'PresentMon non trovato: il rapporto non avrà gli FPS.' }
    elseif ($permesso -eq 2) { & $e 'Misura degli FPS' 'info' 'Manca il permesso di Windows per leggere i fotogrammi. Si dà una volta sola e vale dopo un riavvio.' 'ordine:permessoFps' }
    elseif ($permesso -eq 1) { & $e 'Misura degli FPS' 'info' 'Permesso dato: riavvia il PC per usarlo.' }
    else { & $e 'Misura degli FPS' 'ok' 'Pronta: a ogni partita vedrai FPS e scatti.' }
    if ($nv) { Consigli-Nvidia $nv $hz; Ritorno-Nvidia $nv }
}
