# Modalità Gioco AI: funzioni. Questo file non fa niente da solo: lo caricano modalita-gioco.ps1 e prove.ps1.
# Regola fissa: il processo del gioco non viene MAI aperto né modificato. ID, nome, percorso e tempi si leggono da Windows (WMI).

$Versione = '4.0.0'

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
        cartelleGiochi     = @()          # in più rispetto a Steam, Epic e Xbox, trovate da sole
        nonGiochi          = @('*\wallpaper_engine\*', '*\SteamVR\*', '*\Lossless Scaling\*', '*launcher*.exe')
        escludi            = @()          # nomi di programmi da non trattare mai come giochi
        ollama             = @{ indirizzo = 'http://127.0.0.1:11434' }
        comfyui            = @{ porta = 8188; azione = 'libera'; percorso = '' }   # libera | chiudi | niente
        contenitoriDocker  = @()          # contenitori da fermare e poi riaccendere
        memoriaVideo       = @{ impara = $true; margineGB = 1; giochi = @{} }      # giochi: nome programma -> GB che gli servono
        rallentaSempre     = @('ollama', 'com.docker.backend')
        alleggerisciRam    = @()          # programmi di cui spostare su disco la RAM ferma (restano aperti)
        alleggerisciComandi = @()         # come sopra, ma riconosciuti dalla riga di comando
        bilanciamento      = @{ attivo = $true; cpuTotaleMinima = 50; coreMinimi = 0.5; letture = 2; proteggi = @() }
        potenza            = @{ controlla = $true; minimoWatt = 0; attivitaAfterburner = '' }   # 0 = 95% del valore di fabbrica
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
    if ($c.intervalloSecondi -lt 1) { throw "config.json: 'intervalloSecondi' deve essere almeno 1" }
    return $c
}

# Cambia solo la voce "modo", senza toccare il resto del file
function Scrivi-Modo($file, $modo) {
    $t = [IO.File]::ReadAllText($file)
    $n = if ($t -match '"modo"\s*:') { $t -replace '("modo"\s*:\s*)"[^"]*"', "`$1`"$modo`"" } else { ([regex]'\{').Replace($t, "{`r`n  `"modo`": `"$modo`",", 1) }
    [IO.File]::WriteAllText($file, $n, (New-Object Text.UTF8Encoding $false))
}

# ---------- Registro e avvisi ----------

function Scrivi($msg) { Add-Content -LiteralPath $FileLog -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $msg" -Encoding UTF8 }

function Notifica($testo, $tipo = 'Info') {
    if ($script:Icona) { try { $script:Icona.ShowBalloonTip(8000, 'Modalità Gioco AI', $testo, $tipo) } catch { Scrivi "  notifica non riuscita: $($_.Exception.Message)" } }
}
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
        if ($noto -or $uso[$id] -ge $Cfg.sogliaSconosciuti) { return [pscustomobject]@{ Id = [int]$id; Nome = $nome; Noto = $noto; Uso = [math]::Round($uso[$id]) } }
    }
}

# ---------- Stato della scheda video ----------

function Stato-Scheda {
    if (-not (Get-Command nvidia-smi -ErrorAction SilentlyContinue)) { return $null }
    $r = nvidia-smi --query-gpu=power.draw,power.limit,power.default_limit,temperature.gpu,memory.used,memory.total --format=csv,noheader,nounits 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $r) { return $null }
    try { $v = @("$(@($r)[0])".Split(',') | ForEach-Object { [double]::Parse($_.Trim(), [cultureinfo]::InvariantCulture) }) } catch { return $null }
    [pscustomobject]@{ Watt = $v[0]; Limite = $v[1]; LimiteFabbrica = $v[2]; Gradi = $v[3]; UsataGB = [math]::Round($v[4] / 1024, 2); TotaleGB = [math]::Round($v[5] / 1024, 2) }
}

function Memoria-Video-Gioco($id) {
    $s = (Get-Counter "\GPU Process Memory(pid_${id}_*)\Dedicated Usage" -ErrorAction SilentlyContinue).CounterSamples
    if ($s) { [math]::Round(($s | Measure-Object CookedValue -Sum).Sum / 1GB, 2) } else { 0 }
}

function Watt-Minimi($s) { if ($Cfg.potenza.minimoWatt -gt 0) { $Cfg.potenza.minimoWatt } else { [math]::Round($s.LimiteFabbrica * 0.95) } }

# Un limite di potenza sceso per sbaglio può togliere metà delle prestazioni senza nessun errore
function Controlla-Potenza {
    if (-not $Cfg.potenza.controlla) { return }
    $s = Stato-Scheda
    if (-not $s) { return }
    $minimo = Watt-Minimi $s
    if ($s.Limite -ge $minimo) { Scrivi "  Potenza: limite a $($s.Limite) W, giusto"; return }
    Scrivi "  Potenza: limite a $($s.Limite) W, sotto il minimo di $minimo W"
    $att = $Cfg.potenza.attivitaAfterburner
    if ($att) {
        try {
            Stop-ScheduledTask -TaskName $att -ErrorAction Stop; Start-Sleep -Seconds 2
            Start-ScheduledTask -TaskName $att -ErrorAction Stop; Start-Sleep -Seconds 8
            $s = Stato-Scheda
            if ($s -and $s.Limite -ge $minimo) { Scrivi "  Potenza: rimessa a $($s.Limite) W"; return }
        } catch { Scrivi "  Afterburner non riavviato: $($_.Exception.Message)" }
    }
    Avvisa "La scheda video è limitata a $($s.Limite) W su $($s.LimiteFabbrica). Controlla il profilo in MSI Afterburner."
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
            Scrivi "  Ollama: tolto $($m.Nome) ($($m.GB) GB di memoria video)"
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
            if ($Cfg.comfyui.percorso -and $p.Path -like $Cfg.comfyui.percorso) { Stop-Process -Id $p.Id -Force -ErrorAction Stop; Scrivi '  ComfyUI: chiuso' }
            elseif (-not $script:ComfyLiberato) { Scrivi '  ComfyUI: NON chiuso, il percorso non corrisponde a comfyui.percorso'; $script:ComfyLiberato = $true }
        } elseif (-not $script:ComfyLiberato) {
            Invoke-RestMethod "http://127.0.0.1:$porta/free" -Method Post -Body '{"unload_models":true,"free_memory":true}' -ContentType 'application/json' -TimeoutSec 10 | Out-Null
            $script:ComfyLiberato = $true
            Scrivi '  ComfyUI: memoria video liberata'
        }
    } catch { Scrivi "  ComfyUI: $($_.Exception.Message)" }
}

# ---------- Stato su disco: serve a rimettere tutto a posto anche dopo un riavvio ----------

function Leggi-Stato {
    $s = @{ contenitori = @(); priorita = @() }
    if (Test-Path -LiteralPath $FileStato) {
        try { $j = Get-Content -LiteralPath $FileStato -Raw -Encoding UTF8 | ConvertFrom-Json; $s.contenitori = @($j.contenitori | Where-Object { $_ }); $s.priorita = @($j.priorita | Where-Object { $_ }) }
        catch { Scrivi '  in-gioco.flag illeggibile: ripristino solo le priorità conosciute' }
    }
    return $s
}
function Salva-Stato($s) { @{ contenitori = @($s.contenitori); priorita = @($s.priorita) } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $FileStato -Encoding UTF8 }

# Il ricordo si scrive PRIMA di fermare: se il PC si spegne in quel momento, al riavvio si sa cosa riaccendere
function Ferma-Contenitori {
    foreach ($c in $Cfg.contenitoriDocker) {
        if ("$(docker inspect -f '{{.State.Running}}' $c 2>$null)" -ne 'true') { continue }
        $s = Leggi-Stato
        if ($s.contenitori -notcontains $c) { $s.contenitori += $c; Salva-Stato $s }
        docker stop $c 2>$null | Out-Null
        Scrivi $(if ($LASTEXITCODE -eq 0) { "  Docker: fermato $c" } else { "  Docker: $c NON fermato" })
    }
}

# ---------- Priorità ----------

function Cambia-Priorita($id, $nome, $classe) {
    try {
        $p = Get-Process -Id $id -ErrorAction Stop
        if ($p.ProcessName -ne $nome) { return $false }
        $prima = "$($p.PriorityClass)"
        if (-not $prima -or $prima -in 'Idle', $classe) { return $false }
        $avvio = "$($p.StartTime.Ticks)"
        $s = Leggi-Stato
        if (-not ($s.priorita | Where-Object { $_.id -eq $id -and $_.avvio -eq $avvio })) { $s.priorita += [pscustomobject]@{ id = $id; nome = $nome; avvio = $avvio; prima = $prima }; Salva-Stato $s }
        $p.PriorityClass = $classe
        return $true
    } catch { return $false }   # programmi di sistema o avviati da amministratore: si lasciano stare
}

function Rimetti-Priorita($soloIds = $null) {
    $s = Leggi-Stato; $restano = @()
    foreach ($r in $s.priorita) {
        if ($null -ne $soloIds -and $soloIds -notcontains $r.id) { $restano += $r; continue }
        try { $p = Get-Process -Id $r.id -ErrorAction Stop; if ($p.ProcessName -eq $r.nome -and "$($p.StartTime.Ticks)" -eq $r.avvio) { $p.PriorityClass = $r.prima } } catch { }
    }
    $s.priorita = $restano; Salva-Stato $s
}

# Fotografia dei processi letta da WMI: nessun processo viene aperto
function Foto-Processi {
    $f = @{}
    foreach ($p in Get-CimInstance -Query 'SELECT ProcessId,ParentProcessId,Name,ExecutablePath,KernelModeTime,UserModeTime FROM Win32_Process') {
        $f[[int]$p.ProcessId] = [pscustomobject]@{ Id = [int]$p.ProcessId; Padre = [int]$p.ParentProcessId; Nome = $p.Name -replace '\.exe$', ''; Percorso = $p.ExecutablePath; Secondi = ($p.KernelModeTime + $p.UserModeTime) / 1e7 }
    }
    return $f
}

# Non si toccano mai: audio, sistema, voce, registrazione, overlay e anti-cheat
$ProteggiBase = 'System', 'System Idle Process', 'Registry', 'Memory Compression', 'audiodg', 'dwm', 'csrss', 'wininit', 'winlogon', 'services', 'lsass', 'svchost', 'explorer', 'fontdrvhost',
    'discord', 'obs64', 'obs32', 'steam', 'teamspeak3', 'ts3client_win64', 'rtss', 'rtsshooksloader64', 'encoderserver', 'encoderserver64', 'msiafterburner', 'nvcontainer', 'nvidia share', 'nvidia overlay', 'presentmon*',
    'easyanticheat*', 'beservice*', 'battleye*', 'vgc', 'vgtray', 'faceit*', 'gameguard*', 'xigncode*', 'sunshine', 'apollo', 'vrserver', 'vrcompositor'

# Chi disturba: solo se il processore è davvero carico, e solo chi ne usa tanto. Il gioco e la sua famiglia sono esclusi.
# Il consumo si somma per programma: col processore conteso ogni singolo processo ne ottiene poco e da solo sembrerebbe innocuo.
function Scegli-Disturbatori($prima, $dopo, $secondi, $nCore, $g, $cfgB) {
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
    if (100 * $tot / $nCore -lt $cfgB.cpuTotaleMinima) { return @() }
    foreach ($n in ($candidati | Group-Object Nome)) {
        $somma = ($n.Group | Measure-Object Core -Sum).Sum
        if ($somma -ge $cfgB.coreMinimi) { [pscustomobject]@{ Nome = $n.Name; Core = [math]::Round($somma, 1); Ids = @($n.Group.Id) } }
    }
}

function Bilancia($g) {
    if (-not $Cfg.bilanciamento.attivo) { return }
    $ora = Get-Date; $dopo = Foto-Processi
    if ($g.Foto) {
        $dist = @(Scegli-Disturbatori $g.Foto $dopo ([math]::Max(0.5, ($ora - $g.FotoOra).TotalSeconds)) ([Environment]::ProcessorCount) $g $Cfg.bilanciamento)
        $nomi = @($dist | ForEach-Object { $_.Nome })
        foreach ($d in $dist) {
            $g.Conta[$d.Nome] = 1 + $g.Conta[$d.Nome]
            if ($g.Conta[$d.Nome] -lt $Cfg.bilanciamento.letture) { continue }
            $nuovi = @($d.Ids | Where-Object { Cambia-Priorita $_ $d.Nome 'BelowNormal' })
            if (-not $nuovi) { continue }
            if (-not $g.Frenati.ContainsKey($d.Nome)) { $g.Frenati[$d.Nome] = @{ Calma = 0; Ids = @() }; Scrivi "  Bilanciamento: $($d.Nome) usava $($d.Core) core, ora cede il passo al gioco" }
            $g.Frenati[$d.Nome].Ids += $nuovi
        }
        foreach ($n in @($g.Conta.Keys)) { if ($nomi -notcontains $n) { $g.Conta.Remove($n) } }
        # Chi si calma per 3 letture torna subito come prima
        foreach ($n in @($g.Frenati.Keys)) {
            if ($nomi -contains $n) { $g.Frenati[$n].Calma = 0; continue }
            $g.Frenati[$n].Calma++
            if ($g.Frenati[$n].Calma -ge 3) { Rimetti-Priorita $g.Frenati[$n].Ids; $g.Frenati.Remove($n); Scrivi "  Bilanciamento: $n si è calmato, torna come prima" }
        }
    }
    $g.Foto = $dopo; $g.FotoOra = $ora
}

function Rallenta-Fissi {
    if (-not $Cfg.rallentaSempre.Count) { return }
    $n = 0
    foreach ($p in Get-Process -Name $Cfg.rallentaSempre -ErrorAction SilentlyContinue) { if (Cambia-Priorita $p.Id $p.ProcessName 'Idle') { $n++ } }
    if ($n) { Scrivi "  Priorità minima a $n programmi in background" }
}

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
}

# ---------- Misura dei fotogrammi ----------

function Trova-PresentMon {
    if ($Cfg.fotogrammi.presentMon) { if (Test-Path -LiteralPath $Cfg.fotogrammi.presentMon) { return $Cfg.fotogrammi.presentMon }; Scrivi "PresentMon non trovato in $($Cfg.fotogrammi.presentMon)"; return $null }
    $cartelle = @("${env:ProgramFiles(x86)}\RivaTuner Statistics Server")
    foreach ($k in 'HKLM:\SOFTWARE\WOW6432Node\Unwinder\RTSS', 'HKLM:\SOFTWARE\Unwinder\RTSS') { $v = (Get-ItemProperty $k -ErrorAction SilentlyContinue).InstallPath; if ($v) { $cartelle += $(if ($v -like '*.exe') { Split-Path $v } else { $v }) } }
    foreach ($c in $cartelle) {
        $f = Get-ChildItem "$c\Plugins\Client\PresentMonDataProvider\PresentMon-2*-x64.exe" -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
        if ($f) { return $f.FullName }
    }
    $cmd = Get-Command 'PresentMon*.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
}

# Millisecondi di ogni fotogramma. Se il gioco ha più superfici si tiene quella con più fotogrammi.
function Leggi-Fotogrammi($csv) {
    $gruppi = @{}; $iMs = -1; $iSup = -1
    $r = New-Object IO.StreamReader $csv
    try {
        $testa = "$($r.ReadLine())".Split(',')
        $iMs = [array]::IndexOf($testa, 'MsBetweenPresents'); $iSup = [array]::IndexOf($testa, 'SwapChainAddress')
        if ($iMs -lt 0 -or $iSup -lt 0) { return @() }
        while ($null -ne ($riga = $r.ReadLine())) {
            $c = $riga.Split(','); $ms = 0.0
            if ($c.Length -ne $testa.Length -or -not [double]::TryParse($c[$iMs], 'Float', [cultureinfo]::InvariantCulture, [ref]$ms) -or $ms -le 0) { continue }
            if (-not $gruppi.ContainsKey($c[$iSup])) { $gruppi[$c[$iSup]] = New-Object Collections.Generic.List[double] }
            $gruppi[$c[$iSup]].Add($ms)
        }
    } finally { $r.Dispose() }
    if (-not $gruppi.Count) { return @() }
    return ($gruppi.Values | Sort-Object Count -Descending | Select-Object -First 1).ToArray()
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
            if (Test-Path -LiteralPath $csv) { $f = @(Leggi-Fotogrammi $csv); if ($f.Count) { $g.Ms.AddRange([double[]]$f) } }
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
        Id = $t.Id; Nome = $t.Nome; Inizio = Get-Date; Modo = Scegli-Modo $t.Nome; UltimoUso = Get-Date; UltimoControllo = Get-Date
        Watt = New-Object Collections.Generic.List[double]; Limite = New-Object Collections.Generic.List[double]; Gradi = New-Object Collections.Generic.List[double]
        Video = New-Object Collections.Generic.List[double]; Ram = New-Object Collections.Generic.List[double]; Ms = New-Object Collections.Generic.List[double]
        PiccoGB = 0.0; ModelliRimasti = $false; Foto = $null; FotoOra = $null; Conta = @{}; Frenati = @{}
        Pm = $null; PmFile = ''; PmProssimo = (Get-Date).AddSeconds([math]::Min(60, $Cfg.fotogrammi.ogniSecondi))
    }
}

function Entra-In-Gioco($g, $descr) {
    Scrivi "GIOCO rilevato: $descr - modo $($g.Modo)"
    $script:OllamaMuto = $false; $script:ComfyLiberato = $false; $script:PmMuto = $false
    if ($g.Modo -ne 'attiva') { if (Test-Path -LiteralPath $FileStato) { $null = Ripristina }; return }   # la misura «senza» deve partire dal PC com'è di solito
    if (-not (Test-Path -LiteralPath $FileStato)) { Salva-Stato @{ contenitori = @(); priorita = @() } }
    # Un errore in un passo non deve saltare gli altri
    foreach ($passo in { Bilancia $g }, { Svuota-Ollama $g }, { Svuota-ComfyUI }, { Ferma-Contenitori }, { Rallenta-Fissi }, { Alleggerisci-Ram }, { Controlla-Potenza }) {
        try { & $passo } catch { Scrivi "  errore in «$("$passo".Trim())»: $($_.Exception.Message)" }
    }
}

function Controllo-Minuto($g, $uso) {
    $g.UltimoControllo = Get-Date
    $s = Stato-Scheda
    if ($s) { $g.Watt.Add($s.Watt); $g.Limite.Add($s.Limite); $g.Gradi.Add($s.Gradi); $g.Video.Add($s.UsataGB) }
    $g.PiccoGB = [math]::Max($g.PiccoGB, (Memoria-Video-Gioco $g.Id))
    $g.Ram.Add((Ram-Libera))
    if ($uso[$g.Id] -ge 10) { $g.UltimoUso = Get-Date }
    if ($g.Modo -eq 'attiva') { Svuota-Ollama $g; Svuota-ComfyUI; Ferma-Contenitori }
}

# $true solo quando è davvero tutto a posto; altrimenti si riprova al giro dopo (Docker all'avvio ci mette un po')
function Ripristina {
    Rimetti-Priorita
    $s = Leggi-Stato
    foreach ($c in @($s.contenitori)) {
        docker start $c 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) { return $false }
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
        MemoriaVideoMassimaGB = Massimo $g.Video; MemoriaVideoGiocoGB = $g.PiccoGB; RamLiberaMinimaGB = Minimo $g.Ram
    }
    Scrivi ('  Rapporto: ' + (($riga.PSObject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ', '))
    $riga | Export-Csv -LiteralPath $FilePartite -Append -NoTypeInformation -Delimiter ';' -Encoding UTF8
    try { Impara-Memoria $g } catch { Scrivi "  memoria del gioco non salvata: $($_.Exception.Message)" }
    if ($Cfg.notificaFine -and $c) { Notifica "$($g.Nome): $($riga.Minuti) minuti, $($c.Fps) FPS medi, 1% low $($c.Low1)" }
}
