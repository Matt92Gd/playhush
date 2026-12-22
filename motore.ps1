# Modalità Gioco: funzioni. Questo file non fa niente da solo: lo caricano il programma (con ciclo.ps1) e prove.ps1.
# Regola fissa: il processo del gioco non viene MAI aperto né modificato. ID, nome, percorso e tempi si leggono da Windows (WMI).

$Versione = '5.1.0'

# ---------- Configurazione ----------

function Config-Base {
    @{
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
        ollama             = @{ indirizzo = 'http://127.0.0.1:11434' }
        comfyui            = @{ porta = 8188; azione = 'libera'; percorso = '' }   # libera | chiudi | niente
        contenitoriDocker  = @()          # contenitori da fermare e poi riaccendere
        memoriaVideo       = @{ impara = $true; margineGB = 1; giochi = @{} }      # giochi: nome programma -> GB che gli servono
        rallentaSempre     = @('ollama', 'com.docker.backend')
        sfondo             = @{ attivo = $true }      # durante il gioco tutti i programmi in background passano dopo il gioco
        chiudiProgrammi    = @()          # programmi da chiudere mentre giochi e riaprire dopo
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

function Scrivi($msg) { Add-Content -LiteralPath $FileLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $msg" -Encoding UTF8 }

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

function Stato-Scheda {
    $r = Comando 'nvidia-smi' '--query-gpu=power.draw,power.limit,power.default_limit,temperature.gpu,memory.used,memory.total,utilization.gpu,name --format=csv,noheader,nounits'
    if ($Codice -ne 0 -or -not $r) { return $null }
    $c = "$(@($r)[0])".Split(',')
    try { $v = @($c[0..6] | ForEach-Object { [double]::Parse($_.Trim(), [cultureinfo]::InvariantCulture) }) } catch { return $null }
    [pscustomobject]@{ Watt = $v[0]; Limite = $v[1]; LimiteFabbrica = $v[2]; Gradi = $v[3]; UsataGB = [math]::Round($v[4] / 1024, 2); TotaleGB = [math]::Round($v[5] / 1024, 2); Uso = $v[6]; Nome = $c[7].Trim() }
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
function Stato-Profilo {
    $n = [int]$Cfg.potenza.profiloAfterburner
    $r = @{ Numero = $n; Attivo = $null; Avvio = $false; Testo = '' }
    if (-not $n) { $r.Testo = 'Nessun profilo scelto'; return $r }
    $vivo = Leggi-Afterburner
    if (-not $vivo) { $r.Attivo = $false; $r.Testo = 'MSI Afterburner è chiuso'; return $r }
    $dir = Cartella-Afterburner
    $id = "$(@(Comando 'nvidia-smi' '--query-gpu=pci.device_id --format=csv,noheader')[0])".Trim()   # 0x278310DE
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
    $s = Stato-Scheda; $p = Stato-Profilo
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
                $s = Stato-Scheda; $p = Stato-Profilo; $watt = if ($s) { ", limite $($s.Limite) W" }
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
    'modalitagioco*', 'spotify', 'taskmgr', 'voicemeeter*', 'steelseries*', 'lghub*', 'razer*', 'icue*', 'ds4windows', 'dsx', 'rewasd*', 'joytokey', 'gamebar*', 'gamingservices*', 'xboxpcapp*', 'losslessscaling', 'gameinput*', '*audio*', 'nordvpn*', '*vpn*', 'wireguard', 'tailscale*',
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

function Bilancia($g) {
    if (-not $Cfg.bilanciamento.attivo) { return }
    $classe = if ($Cfg.sfondo.attivo) { 'Idle' } else { 'BelowNormal' }   # se lo sfondo è già un gradino sotto, chi esagera scende all'ultimo
    $ora = Get-Date; $dopo = Foto-Processi
    if ($g.Foto) {
        $dist = @(Scegli-Disturbatori $g.Foto $dopo ([math]::Max(0.5, ($ora - $g.FotoOra).TotalSeconds)) ([Environment]::ProcessorCount) $g $Cfg.bilanciamento @($g.Frenati.Keys))
        Adotta-Core $dopo $g.Id
        $nomi = @($dist | ForEach-Object { $_.Nome })
        foreach ($d in $dist) {
            $g.Conta[$d.Nome] = 1 + $g.Conta[$d.Nome]
            if ($g.Conta[$d.Nome] -lt $Cfg.bilanciamento.letture) { continue }
            $nuovi = @($d.Ids | Where-Object { Cambia-Priorita $_ $d.Nome $classe })
            $spostati = @(Limita-Core @($d.Ids | ForEach-Object { [pscustomobject]@{ Id = $_; Nome = $d.Nome } }) $d.Nome)
            if (-not $nuovi -and -not $spostati) { continue }
            if (-not $g.Frenati.ContainsKey($d.Nome)) { $g.Frenati[$d.Nome] = @{ Calma = 0; Ids = @() }; Scrivi "  Bilanciamento: $($d.Nome) usava $($d.Core) thread, ora cede il passo al gioco$(if ($spostati) { " e resta su $($Cfg.bilanciamento.coreConcessi) core" })" }
            $g.Frenati[$d.Nome].Ids += $nuovi
        }
        foreach ($n in @($g.Conta.Keys)) { if ($nomi -notcontains $n) { $g.Conta.Remove($n) } }
        # Chi si calma per 3 letture torna subito come prima
        foreach ($n in @($g.Frenati.Keys)) {
            if ($nomi -contains $n) { $g.Frenati[$n].Calma = 0; continue }
            $g.Frenati[$n].Calma++
            if ($g.Frenati[$n].Calma -ge 3) { Rimetti-Priorita $g.Frenati[$n].Ids; Rimetti-Core { $_.capo -eq $n }; $g.Frenati.Remove($n); Scrivi "  Bilanciamento: $n si è calmato, torna come prima" }
        }
    }
    Segna 'processore' $(if ($g.Frenati.Count) { "Frenati adesso$(if (@((Leggi-Stato).core).Count) { ", su $($Cfg.bilanciamento.coreConcessi) core" }): $(@($g.Frenati.Keys) -join ', ')" } else { 'Nessun programma disturba il gioco' })
    $g.Foto = $dopo; $g.FotoOra = $ora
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

# Si chiede di chiudersi come con la X: mai forzare, potrebbe esserci un lavoro da salvare
function Chiudi-Programmi {
    $chiusi = @()
    foreach ($nome in $Cfg.chiudiProgrammi) {
        if (Protetto $nome) { Scrivi "  $nome è protetto: non lo chiudo"; continue }
        $p = @(Get-Process -Name $nome -ErrorAction SilentlyContinue); if (-not $p) { continue }
        $file = "$($p[0].Path)"
        if (-not $file -or $file -like '*\WindowsApps\*') { Scrivi "  $nome non si potrebbe riaprire da solo: lo lascio aperto"; continue }
        $s = Leggi-Stato
        if ($s.programmi -notcontains $file) { $s.programmi = @($s.programmi) + $file; Salva-Stato $s }
        foreach ($x in $p) { try { [void]$x.CloseMainWindow() } catch { } }
        $fine = (Get-Date).AddSeconds(8); while ((Get-Date) -lt $fine -and (Get-Process -Name $nome -ErrorAction SilentlyContinue)) { Start-Sleep -Milliseconds 250 }
        if (Get-Process -Name $nome -ErrorAction SilentlyContinue) {
            Scrivi "  $nome non si è chiuso (forse ha qualcosa da salvare o resta vicino all'orologio): lo lascio aperto"
            $s = Leggi-Stato; $s.programmi = @($s.programmi | Where-Object { $_ -ne $file }); Salva-Stato $s
        } else { Scrivi "  Chiuso $nome, si riapre dopo il gioco"; $chiusi += $nome }
    }
    if ($chiusi) { Segna 'programmi' "Chiusi: $($chiusi -join ', ')" }
}
function Riapri-Programmi {
    $s = Leggi-Stato
    foreach ($f in @($s.programmi)) {
        $nome = [IO.Path]::GetFileNameWithoutExtension($f)
        if ((Test-Path -LiteralPath $f) -and -not (Get-Process -Name $nome -ErrorAction SilentlyContinue)) { try { Start-Process -FilePath $f -WindowStyle Minimized; Scrivi "  Riaperto $nome" } catch { Scrivi "  $nome non riaperto: $($_.Exception.Message)" } }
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
    if (-not ('ModalitaGioco.Memoria' -as [type])) { Add-Type -Namespace ModalitaGioco -Name Memoria -MemberDefinition '[DllImport("psapi.dll")] public static extern bool EmptyWorkingSet(IntPtr h);' }
    $prima = Ram-Libera; $ok = 0
    foreach ($p in $elenco) { try { if ([ModalitaGioco.Memoria]::EmptyWorkingSet($p.Handle)) { $ok++ } } catch { } }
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
function Trova-PresentMon {
    if ($Cfg.fotogrammi.presentMon) { if (Test-Path -LiteralPath $Cfg.fotogrammi.presentMon) { return $Cfg.fotogrammi.presentMon }; Scrivi "PresentMon non trovato in $($Cfg.fotogrammi.presentMon)"; return $null }
    foreach ($c in Cartelle-RivaTuner) {
        $f = Get-ChildItem "$c\Plugins\Client\PresentMonDataProvider\PresentMon-2*-x64.exe" -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
        if ($f) { return $f.FullName }
    }
    $cmd = Get-Command 'PresentMon*.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
}

# Millisecondi di ogni fotogramma. Se il gioco ha più superfici si tiene quella con più fotogrammi.
# In $script:Presentazione resta come arrivano allo schermo: direttamente («Independent Flip») o passando dal compositore di Windows («Composed»).
function Leggi-Fotogrammi($csv) {
    $gruppi = @{}; $modi = @{}; $iMs = -1; $iSup = -1; $script:Presentazione = ''
    $r = New-Object IO.StreamReader $csv
    try {
        $testa = "$($r.ReadLine())".Split(',')
        $iMs = [array]::IndexOf($testa, 'MsBetweenPresents'); $iSup = [array]::IndexOf($testa, 'SwapChainAddress'); $iModo = [array]::IndexOf($testa, 'PresentMode')
        if ($iMs -lt 0 -or $iSup -lt 0) { return @() }
        while ($null -ne ($riga = $r.ReadLine())) {
            $c = $riga.Split(','); $ms = 0.0
            if ($c.Length -ne $testa.Length -or -not [double]::TryParse($c[$iMs], 'Float', [cultureinfo]::InvariantCulture, [ref]$ms) -or $ms -le 0) { continue }
            if (-not $gruppi.ContainsKey($c[$iSup])) { $gruppi[$c[$iSup]] = New-Object Collections.Generic.List[double] }
            $gruppi[$c[$iSup]].Add($ms)
            if ($iModo -ge 0) { $modi["$($c[$iSup])|$($c[$iModo])"]++ }
        }
    } finally { $r.Dispose() }
    if (-not $gruppi.Count) { return @() }
    $sup = ($gruppi.GetEnumerator() | Sort-Object { $_.Value.Count } -Descending | Select-Object -First 1).Key
    $m = $modi.GetEnumerator() | Where-Object { $_.Key -like "$sup|*" } | Sort-Object Value -Descending | Select-Object -First 1
    if ($m) { $script:Presentazione = $m.Key.Split('|')[1] }
    return $gruppi[$sup].ToArray()
}

# FPS medi, 1% low (media dell'1% di fotogrammi più lenti) e scatti: fotogrammi lunghi almeno 2,5 volte il normale e oltre 20 ms
function Conti-Fotogrammi([double[]]$ms) {
    if (-not $ms -or $ms.Count -lt 100) { return $null }
    $o = [double[]]$ms.Clone(); [array]::Sort($o); [array]::Reverse($o)
    $tot = 0.0; foreach ($x in $o) { $tot += $x }
    $n = [math]::Ceiling($o.Count * 0.01); $lenti = 0.0; for ($i = 0; $i -lt $n; $i++) { $lenti += $o[$i] }
    $soglia = [math]::Max(20, 2.5 * $o[[int]($o.Count / 2)]); $scatti = 0; foreach ($x in $o) { if ($x -lt $soglia) { break }; $scatti++ }
    [pscustomobject]@{ Fps = [math]::Round(1000 * $o.Count / $tot, 1); Low1 = [math]::Round(1000 * $n / $lenti, 1); PeggioreMs = [math]::Round($o[0], 1); ScattiAlMinuto = [math]::Round($scatti / ($tot / 60000), 2) }
}

# Un campione ogni tanto: registrare sempre peserebbe decine di MB all'ora. Il file grezzo si cancella appena letto.
function Misura-Fotogrammi($g) {
    if (-not $script:PresentMon) { return }
    if ($g.Pm) {
        if (-not $g.Pm.HasExited) { return }
        $csv = $g.PmFile
        try {
            if (Test-Path -LiteralPath $csv) { $f = @(Leggi-Fotogrammi $csv); if ($f.Count) { $g.Ms.AddRange([double[]]$f); $g.Ultima = Conti-Fotogrammi $f; $g.Presentazione = $script:Presentazione; Controlla-Presentazione $g; Pubblica } }
            elseif ($g.Pm.ExitCode -ne 0 -and -not $script:PmMuto) { Scrivi '  PresentMon non ha registrato: serve far parte del gruppo «Performance Log Users» (vedi README)'; $script:PmMuto = $true }
        } catch { Scrivi "  fotogrammi non letti: $($_.Exception.Message)" }
        Remove-Item -LiteralPath $csv -ErrorAction SilentlyContinue
        $g.Pm = $null
    } elseif ((Get-Date) -ge $g.PmProssimo) {
        $g.PmProssimo = (Get-Date).AddSeconds($Cfg.fotogrammi.ogniSecondi)
        $g.PmFile = "$Dati\fotogrammi-$($g.Id).csv"
        Remove-Item -LiteralPath $g.PmFile -ErrorAction SilentlyContinue
        try {
            $g.Pm = Start-Process $script:PresentMon "--process_id $($g.Id) --output_file `"$($g.PmFile)`" --timed $([int]$Cfg.fotogrammi.durataSecondi) --terminate_after_timed --no_console_stats --session_name ModalitaGiocoAI --stop_existing_session" -WindowStyle Hidden -PassThru
            [void]$g.Pm.Handle   # senza, PowerShell 5.1 perde il codice di uscita
        } catch { Scrivi "  PresentMon non parte: $($_.Exception.Message)"; $script:PresentMon = $null }
    }
}

function Chiudi-Misura($g) {
    if (-not $g.Pm) { return }
    if (-not $g.Pm.HasExited) {
        # Chiede a PresentMon di fermarsi per bene, così il file è completo
        Start-Process $script:PresentMon '--terminate_existing_session --session_name ModalitaGiocoAI' -WindowStyle Hidden -Wait -ErrorAction SilentlyContinue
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
        Pm = $null; PmFile = ''; PmProssimo = (Get-Date).AddSeconds([math]::Min(60, $Cfg.fotogrammi.ogniSecondi))
    }
}

function Entra-In-Gioco($g, $descr) {
    Scrivi "GIOCO rilevato: $descr - modo $($g.Modo)"
    $script:Fatto = @{}; $script:OllamaMuto = $false; $script:ComfyLiberato = $false; $script:PmMuto = $false
    if ($g.Modo -ne 'attiva') { if (Test-Path -LiteralPath $FileStato) { $null = Ripristina }; try { Controlla-Disco $g } catch { Scrivi "  disco non controllato: $($_.Exception.Message)" }; return }   # la misura «senza» deve partire dal PC com'è di solito
    if (-not (Test-Path -LiteralPath $FileStato)) { Salva-Stato @{ contenitori = @(); priorita = @() } }
    # Il gioco non si tocca mai. Unica eccezione: se prima di riconoscerlo era stato frenato come un programma qualsiasi, gli si ridà ciò che gli era stato tolto
    $s = Leggi-Stato
    if (@($s.priorita | Where-Object { $_.id -eq $g.Id }).Count) { Rimetti-Priorita @($g.Id) }
    if (@($s.core | Where-Object { $_.id -eq $g.Id }).Count) { Rimetti-Core { $_.id -eq $g.Id } }
    # Un errore in un passo non deve saltare gli altri
    foreach ($passo in { Bilancia $g }, { Svuota-Ollama $g }, { Svuota-ComfyUI }, { Chiudi-Programmi }, { Ferma-Contenitori }, { Rallenta-Fissi }, { Frena-Sfondo $g }, { Cambia-Piano }, { Alleggerisci-Ram }, { Controlla-Potenza }, { Controlla-Disco $g }) {
        try { & $passo; Pubblica } catch { Scrivi "  errore in «$("$passo".Trim())»: $($_.Exception.Message)" }
    }
}

function Controllo-Minuto($g, $uso) {
    $g.UltimoControllo = Get-Date
    $s = Stato-Scheda
    if ($s) { $g.Watt.Add($s.Watt); $g.Limite.Add($s.Limite); $g.Gradi.Add($s.Gradi); $g.Video.Add($s.UsataGB) }
    $g.PiccoGB = [math]::Max($g.PiccoGB, (Memoria-Video-Gioco $g.Id))
    $g.Ram.Add((Ram-Libera))
    if ($uso[$g.Id] -ge 10) { $g.UltimoUso = Get-Date }
    if ($g.Modo -eq 'attiva') { Svuota-Ollama $g; Svuota-ComfyUI; Ferma-Contenitori; Frena-Sfondo $g }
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

function Finisci-Partita($g) {
    try { Chiudi-Misura $g } catch { Scrivi "  misura non chiusa: $($_.Exception.Message)" }
    $c = Conti-Fotogrammi $g.Ms.ToArray()
    $riga = [pscustomobject][ordered]@{
        Inizio = $g.Inizio.ToString('yyyy-MM-dd HH:mm'); Gioco = $g.Nome; Modo = $g.Modo; Minuti = [math]::Round(((Get-Date) - $g.Inizio).TotalMinutes, 1)
        FpsMedi = $c.Fps; Fps1Low = $c.Low1; FotogrammaPeggioreMs = $c.PeggioreMs; ScattiAlMinuto = $c.ScattiAlMinuto; FotogrammiMisurati = $g.Ms.Count
        WattMedi = Media $g.Watt; LimiteWattMinimo = Minimo $g.Limite; GradiMassimi = Massimo $g.Gradi
        MemoriaVideoMassimaGB = Massimo $g.Video; MemoriaVideoGiocoGB = $g.PiccoGB; RamLiberaMinimaGB = Minimo $g.Ram; Titolo = $g.Titolo; Presentazione = $g.Presentazione
    }
    Scrivi ('  Rapporto: ' + (($riga.PSObject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ', '))
    # File di una versione precedente: si aggiungono una volta sola le colonne che mancano
    if (Test-Path -LiteralPath $FilePartite) {
        $testa = "$(Get-Content -LiteralPath $FilePartite -TotalCount 1 -Encoding UTF8)"; $mancano = @('Titolo', 'Presentazione' | Where-Object { $testa -notlike "*$_*" })
        if ($mancano) {
            $v = @(Import-Csv -LiteralPath $FilePartite -Delimiter ';' -Encoding UTF8)
            foreach ($x in $v) { foreach ($c in $mancano) { $x | Add-Member -NotePropertyName $c -NotePropertyValue $(if ($c -eq 'Titolo') { $x.Gioco } else { '' }) } }
            $v | Export-Csv -LiteralPath $FilePartite -NoTypeInformation -Delimiter ';' -Encoding UTF8
        }
    }
    $riga | Export-Csv -LiteralPath $FilePartite -Append -NoTypeInformation -Delimiter ';' -Encoding UTF8
    try { Impara-Memoria $g } catch { Scrivi "  memoria del gioco non salvata: $($_.Exception.Message)" }
    if ($Cfg.notificaFine -and $c) { Notifica "$($g.Titolo): $($riga.Minuti) minuti, $($c.Fps) FPS medi, 1% low $($c.Low1)" }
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
    $cosa = @(if ($d.Scollegamenti) { "si è scollegato $(if ($d.Scollegamenti -eq 1) { 'una volta' } else { "$($d.Scollegamenti) volte" })" }; if ($d.Errori) { "ha dato $(if ($d.Errori -eq 1) { 'un errore' } else { "$($d.Errori) errori" })" }) -join ' e '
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

# ---------- Schermo e scheda NVIDIA: sola lettura ----------

# Impostazioni globali del Pannello NVIDIA: @{ codice = valore }. Mancano quelle mai cambiate. $null senza driver NVIDIA.
function Leggi-Nvidia {
    if (-not ('ModalitaGioco.Nvidia' -as [type])) { return $null }
    try { $r = [ModalitaGioco.Nvidia]::Impostazioni() } catch { return $null }
    if (-not $r) { return $null }
    $h = @{}; foreach ($k in $r.Keys) { $h[[int]$k] = [int]$r[$k] }; return $h
}
function Valore-Nv($nv, $id, $base = 0) { if ($nv -and $nv.ContainsKey($id)) { $nv[$id] } else { $base } }
$NvVSync = 0x00A879CF; $NvLimite = 0x10835002; $NvPotenza = 0x1057EB71; $NvLatenza = 0x007BA09E; $NvTexture = 0x00CE2691; $NvCache = 0x00AC8497; $NvModello = 0x10E41DF3; $NvModelloSi = 0x10E41E01; $NvDlss = 0x10AFB768; $NvGsync = 0x1194F158; $NvVrr = 0x1094F1F7
$VSyncNo = 0x08416747; $VSyncSi = 0x47814940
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
    $limiti = @(if ($rivaTuner) { [pscustomobject]@{ Dove = 'RivaTuner'; Fps = $rivaTuner } }; $n = (Valore-Nv $nv $NvLimite) -band 0x3FF; if ($n) { [pscustomobject]@{ Dove = 'nel Pannello NVIDIA'; Fps = $n } }) | Sort-Object Fps
    $l = @($limiti)[0]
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
function Consigli-Nvidia($nv, $hz) {
    $gsync = [bool](Modo-Gsync $nv); $sotto = if ($hz) { [int][math]::Floor($hz - $hz * $hz / 3600) } else { 0 }   # 144 -> 138, 240 -> 224
    $nomeVSync = @{ $VSyncNo = 'disattivata'; $VSyncSi = 'attivata'; 0x60925292 = 'la decide il gioco'; 0x18888888 = 'rapida' }
    $nomeTexture = @{ -10 = 'alta qualità'; 0 = 'qualità'; 10 = 'prestazioni'; 20 = 'prestazioni elevate' }
    $nomeDlss = @{ 0 = 'prestazioni'; 1 = 'bilanciato'; 2 = 'qualità'; 3 = 'lo scegli nel gioco'; 4 = 'DLAA'; 5 = 'prestazioni ultra' }
    $dice = { param($t, $x) if ($t.ContainsKey([int]$x)) { $t[[int]$x] } else { 'valore particolare' } }
    $vs = Valore-Nv $nv $NvVSync 0x60925292; $lim = (Valore-Nv $nv $NvLimite) -band 0x3FF; $pot = Valore-Nv $nv $NvPotenza 5; $lat = Valore-Nv $nv $NvLatenza; $tex = Valore-Nv $nv $NvTexture; $cache = Valore-Nv $nv $NvCache -1
    $mod = if (Valore-Nv $nv $NvModelloSi) { Valore-Nv $nv $NvModello } else { 0 }; $dlss = Valore-Nv $nv $NvDlss 3
    foreach ($o in 'fps', 'equilibrato', 'qualita') {
        $r = { param($nome, $ora, $giusto, $consiglio, $perche) [pscustomobject]@{ Nome = $nome; Esito = $(if ($giusto) { 'ok' } else { 'info' }); Testo = "Ora: $ora. $(if ($giusto) { 'Va bene così.' } else { "Consigliato: $consiglio." })`n$perche"; Apri = ''; Obiettivo = $o } }
        $max = $o -eq 'fps'
        if ($max) { & $r 'Sincronizzazione verticale' (& $dice $nomeVSync $vs) ($vs -eq $VSyncNo) 'disattivata' 'Nessun fotogramma aspetta lo schermo. In cambio puoi vedere righe orizzontali.' }
        elseif ($gsync) { & $r 'Sincronizzazione verticale' (& $dice $nomeVSync $vs) ($vs -eq $VSyncSi) 'attivata qui e spenta nei giochi' 'Insieme a G-Sync toglie le righe orizzontali anche quando gli FPS oscillano.' }
        else { & $r 'Sincronizzazione verticale' (& $dice $nomeVSync $vs) ($vs -eq 0x60925292) 'la decide il gioco' 'Senza G-Sync conviene scegliere gioco per gioco.' }
        if ($max -or -not $gsync) { & $r 'Frequenza fotogrammi massima' $(if ($lim) { "$lim FPS" } else { 'nessun limite' }) (-not $lim) 'nessun limite' 'Un limite qui vale per tutti i giochi.' }
        elseif ($sotto) { & $r 'Frequenza fotogrammi massima' $(if ($lim) { "$lim FPS" } else { 'nessun limite' }) ($lim -ge $sotto - 6 -and $lim -le $hz - 2) "circa $sotto FPS" "Poco sotto i $hz Hz dello schermo, così G-Sync lavora sempre. Se lo schermo sfarfalla nelle scene scure, conta che gli FPS restino costanti." }
        & $r 'Filtro texture, qualità' (& $dice $nomeTexture $tex) $(if ($max) { $tex -eq 20 } elseif ($o -eq 'qualita') { $tex -eq -10 } else { $tex -eq 0 }) $(if ($max) { 'prestazioni elevate' } elseif ($o -eq 'qualita') { 'alta qualità' } else { 'qualità' }) 'Sulle schede recenti la differenza di FPS è piccola.'
        & $r 'Modalità bassa latenza' $(if ($lat -eq 1) { 'attivata' } elseif ($lat) { "$lat fotogrammi" } else { 'disattivata' }) (-not $lat) 'disattivata' 'Se il gioco ha NVIDIA Reflex usa quello, che lavora meglio. Senza Reflex puoi provarla nel singolo gioco.'
        & $r 'Gestione dell''alimentazione' $(if ($pot -eq 1) { 'prestazioni massime' } else { 'normale' }) ($pot -ne 1) 'normale' 'La scheda sale da sola quando serve. «Prestazioni massime» consuma di più anche a riposo.'
        & $r 'Cache degli shader' $(if ($cache -eq -1) { 'predefinita' } elseif ($cache -eq 0) { 'spenta' } elseif ($cache -ge 1024) { "$([math]::Round($cache / 1024)) GB" } else { "$cache MB" }) ($cache -eq -1 -or $cache -ge 10240) 'predefinita, oppure almeno 10 GB' 'Se è troppo piccola gli shader si ricreano, e il gioco va a scatti.'
        & $r 'Modello DLSS' $(if ($mod -eq 0x00FFFFFF) { 'quello scelto da NVIDIA' } elseif ($mod -ge 1 -and $mod -le 26) { "modello $([char](64 + $mod))" } elseif ($mod) { 'valore particolare' } else { 'lo decide il gioco' }) ($mod -eq 0x00FFFFFF) 'la voce «Consigliato» dell''app NVIDIA' 'Sceglie il modello adatto a ogni modalità DLSS, anche nei giochi che ne usano uno vecchio.'
        $meta = if ($max) { 'Prestazioni, o Prestazioni ultra in 4K' } elseif ($o -eq 'qualita') { 'DLAA, o Qualità se gli FPS non bastano' } else { 'Qualità, poi Bilanciato se gli FPS non bastano' }
        & $r 'DLSS nei giochi' (& $dice $nomeDlss $dlss) $false $meta 'È la voce che cambia di più gli FPS: si sceglie nel menu grafico di ogni gioco.'
    }
}

# ---------- Controllo del PC: sola lettura ----------

function Controlli-PC {
    $e = { param($nome, $esito, $testo, $apri = '') [pscustomobject]@{ Nome = $nome; Esito = $esito; Testo = $testo; Apri = $apri; Obiettivo = '' } }
    $s = Stato-Scheda
    $v = Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Where-Object { $_.CurrentRefreshRate -gt 1 -and $_.MaxRefreshRate -gt 1 } | Sort-Object CurrentHorizontalResolution -Descending | Select-Object -First 1
    if ($v) {
        if ($v.CurrentRefreshRate -lt $v.MaxRefreshRate - 2) { & $e 'Frequenza dello schermo' 'attenzione' "È a $($v.CurrentRefreshRate) Hz ma può arrivare a $($v.MaxRefreshRate): stai perdendo fluidità." 'ms-settings:display-advanced' }
        else { & $e 'Frequenza dello schermo' 'ok' "$($v.CurrentRefreshRate) Hz, il massimo per questa risoluzione." }
    }
    $hz = if ($v) { [int]$v.CurrentRefreshRate } else { 0 }; $nv = Leggi-Nvidia
    $ultima = if (Test-Path -LiteralPath $FilePartite) { Import-Csv -LiteralPath $FilePartite -Delimiter ';' -Encoding UTF8 | Where-Object { $_.Presentazione } | Select-Object -Last 1 }
    Avvisi-Schermo $hz $nv (Mpo-Spento) (Limite-RivaTuner) $ultima
    if ($s) {
        $m = Watt-Minimi $s; $p = Stato-Profilo
        & $e 'Potenza della scheda video' $(if ($s.Limite -ge $m) { 'ok' } else { 'attenzione' }) "Limite $($s.Limite) W, valore di fabbrica $($s.LimiteFabbrica) W."
        & $e 'Profilo di MSI Afterburner' $(if (-not $p.Numero) { 'info' } elseif ($p.Attivo) { 'ok' } else { 'attenzione' }) $(if ($p.Numero) { "$($p.Testo)." } else { 'Se ne usi uno, sceglilo nelle Impostazioni: verrà controllato a ogni partita.' })
        $q = "$(Comando 'nvidia-smi' '--query-gpu=pcie.link.width.current,pcie.link.width.max --format=csv,noheader,nounits' | Select-Object -First 1)".Split(',')
        if ($q.Count -eq 2) { if ([int]$q[0] -lt [int]$q[1]) { & $e 'Collegamento PCIe' 'attenzione' "La scheda usa $([int]$q[0]) linee su $([int]$q[1]): controlla che sia ben inserita nello slot principale." } else { & $e 'Collegamento PCIe' 'ok' "La scheda usa tutte le $([int]$q[1]) linee." } }
        $bar = [regex]::Match("$(Comando 'nvidia-smi' '-q -d MEMORY')", 'BAR1 Memory Usage\s+Total\s+:\s+(\d+)')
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
    if ($script:PresentMon) { & $e 'Misura degli FPS' 'ok' 'PresentMon trovato.' } else { & $e 'Misura degli FPS' 'info' 'PresentMon non trovato: il rapporto non avrà gli FPS.' }
    if ($nv) { Consigli-Nvidia $nv $hz }
}
