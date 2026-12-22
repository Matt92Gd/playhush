# Prove automatiche: usano solo una cartella temporanea, finti server e finti giochi. Non toccano l'installazione vera.
#   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\prove.ps1
# Le tre parti non dipendono l'una dall'altra: senza indicazioni girano insieme, ognuna con la sua cartella.
param([ValidateSet('tutte', 'funzioni', 'programma', 'giro')][string]$Parte = 'tutte')
$ErrorActionPreference = 'Stop'
$qui = $PSScriptRoot
if ($Parte -eq 'tutte') {
    $base = Join-Path ([IO.Path]::GetTempPath()) "modalita-gioco-esiti-$PID"; [void](New-Item -ItemType Directory -Force $base)
    $parti = foreach ($n in 'funzioni', 'programma', 'giro') {
        $p = Start-Process powershell.exe "-NoProfile -ExecutionPolicy Bypass -Command `"[Console]::OutputEncoding = [Text.Encoding]::UTF8; & '$($PSCommandPath.Replace("'", "''"))' -Parte $n; exit `$LASTEXITCODE`"" -WindowStyle Hidden -PassThru -RedirectStandardOutput "$base\$n.txt" -RedirectStandardError "$base\$n.err"
        [void]$p.Handle; [pscustomobject]@{ Nome = $n; P = $p }
    }
    $si = 0; $no = 0; $limite = (Get-Date).AddMinutes(5)
    foreach ($x in $parti) {
        $finita = $x.P.WaitForExit([int][math]::Max(1, ($limite - (Get-Date)).TotalMilliseconds)); if (-not $finita) { & "$env:WINDIR\System32\taskkill.exe" /PID $x.P.Id /T /F | Out-Null }
        $testo = @(Get-Content "$base\$($x.Nome).txt" -Encoding UTF8); $testo | Where-Object { $_ -and $_ -notmatch '^\d+ prove riuscite' }
        # Una parte che si interrompe prima della riga finale conta come fallita
        if ($finita -and "$($testo | Select-Object -Last 1)" -match '^(\d+) prove riuscite, (\d+) fallite$') { $si += [int]$Matches[1]; $no += [int]$Matches[2]; if ($x.P.ExitCode -ne [int]$Matches[2]) { $no++; "  NO   parte «$($x.Nome)»: codice di uscita $($x.P.ExitCode)" } }
        else { $no++; "  NO   parte «$($x.Nome)» interrotta: $(Get-Content "$base\$($x.Nome).err" -Raw)" }
    }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
    "`n$si prove riuscite, $no fallite"
    exit $no
}
$tmp = Join-Path ([IO.Path]::GetTempPath()) "modalita-gioco-prove-$PID"
[void](New-Item -ItemType Directory -Force $tmp)
$script:ok = 0; $script:no = 0
function Prova($nome, [scriptblock]$corpo) { try { & $corpo; $script:ok++; "  ok   $nome" } catch { $script:no++; "  NO   $nome -> $($_.Exception.Message) (riga $($_.InvocationInfo.ScriptLineNumber))" } }
function Uguale($avuto, $atteso, $cosa = '') { if ("$avuto" -ne "$atteso") { throw "$cosa atteso «$atteso», avuto «$avuto»" } }
function Vero($x, $cosa) { if (-not $x) { throw $cosa } }
function Errore([scriptblock]$b, $testo) { try { & $b } catch { if ($_.Exception.Message -like "*$testo*") { return }; throw "errore diverso: $($_.Exception.Message)" }; throw "doveva dare errore: $testo" }
function Aspetta([scriptblock]$cond, $secondi, $cosa) { $f = (Get-Date).AddSeconds($secondi); while ((Get-Date) -lt $f) { if (& $cond) { return }; Start-Sleep -Milliseconds 300 }; throw "tempo scaduto: $cosa" }

. "$qui\motore.ps1"
$Dati = $tmp; $FileLog = "$tmp\log.txt"; $FilePartite = "$tmp\partite.csv"; $FileStato = "$tmp\in-gioco.flag"; $FileMemorie = "$tmp\memoria.json"; $Prova = ''
$Cfg = Config-Base; $script:Cartelle = Trova-CartelleGiochi
if ($Parte -eq 'funzioni') { Add-Type -Path "$qui\src\Nvidia.cs" }

# Finto server HTTP: risponde con testi fissi e annota le richieste
function Finto-Server([hashtable]$risposte) {
    $t = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Loopback), 0; $t.Start()
    $visto = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList))
    $ps = [powershell]::Create()
    [void]$ps.AddScript({ param($t, $risposte, $visto)
        while ($true) {
            try { $c = $t.AcceptTcpClient() } catch { return }
            try {
                $s = $c.GetStream(); $s.ReadTimeout = 1500; $b = New-Object byte[] 8192; $testo = ''
                do {
                    $n = $s.Read($b, 0, $b.Length); $testo += [Text.Encoding]::UTF8.GetString($b, 0, $n)
                    $fine = $testo.IndexOf("`r`n`r`n"); $lungo = if ($testo -match '(?i)Content-Length:\s*(\d+)') { [int]$Matches[1] } else { 0 }
                    if ($testo -match '(?i)Expect: 100-continue' -and $fine -ge 0 -and $testo.Length -lt $fine + 4 + $lungo) { $k = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 100 Continue`r`n`r`n"); $s.Write($k, 0, $k.Length) }
                } while ($n -gt 0 -and ($fine -lt 0 -or $testo.Length -lt $fine + 4 + $lungo))
                $via = $testo.Split(' ')[1]; [void]$visto.Add("$via $($testo.Substring($fine + 4))")
                $r = [Text.Encoding]::UTF8.GetBytes($(if ($risposte[$via]) { $risposte[$via] } else { '{}' }))
                $h = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`nContent-Type: application/json`r`nContent-Length: $($r.Length)`r`nConnection: close`r`n`r`n")
                $s.Write($h, 0, $h.Length); $s.Write($r, 0, $r.Length)
            } catch { } finally { $c.Close() }
        } }).AddArgument($t).AddArgument($risposte).AddArgument($visto)
    [void]$ps.BeginInvoke()
    [pscustomobject]@{ Porta = $t.LocalEndpoint.Port; Visto = $visto; Ascolto = $t }
}
function Finto-Gioco($nome = 'gioco') { [pscustomobject]@{ Id = -5; Nome = $nome; ModelliRimasti = $false; Modo = 'attiva'; PiccoGB = 6.5; Inizio = (Get-Date).AddMinutes(-30) } }
function Foto([array]$righe) { $f = @{}; foreach ($r in $righe) { $f[$r[0]] = [pscustomobject]@{ Id = $r[0]; Padre = $r[1]; Nome = $r[2]; Percorso = $r[3]; Secondi = $r[4] } }; $f }

try {
    if ($Parte -eq 'funzioni') {
    'File'
    Prova 'gli script sono UTF-8 con BOM e senza errori di sintassi' {
        foreach ($f in Get-ChildItem "$qui\*.ps1") {
            $b = [IO.File]::ReadAllBytes($f.FullName); Vero ($b[0] -eq 0xEF -and $b[1] -eq 0xBB) "$($f.Name) senza BOM"
            $e = $null; [void][Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$e); Uguale $e.Count 0 $f.Name
        }
    }

    'Configurazione'
    Prova 'il file di esempio è valido' { Uguale (Leggi-Config "$qui\config.esempio.json").modo 'attiva' }
    Prova 'senza file valgono i valori di base' { Uguale (Leggi-Config "$tmp\non-esiste.json").intervalloSecondi 10 }
    Prova 'i valori scelti si uniscono a quelli di base' {
        Set-Content "$tmp\c.json" '{"modo":"osserva","escludi":["uno"],"memoriaVideo":{"giochi":{"doom":7.5}},"bilanciamento":{"attivo":false}}'
        $c = Leggi-Config "$tmp\c.json"; Uguale $c.modo 'osserva'; Uguale $c.escludi.Count 1; Uguale $c.memoriaVideo.giochi.doom 7.5; Uguale $c.memoriaVideo.margineGB 1; Uguale $c.bilanciamento.attivo $false
    }
    Prova 'una voce sbagliata viene spiegata' {
        Set-Content "$tmp\c.json" '{"mod":"attiva"}'; Errore { Leggi-Config "$tmp\c.json" } "voce sconosciuta 'mod'"
        Set-Content "$tmp\c.json" '{"modo":"turbo"}'; Errore { Leggi-Config "$tmp\c.json" } 'deve essere attiva, osserva o alterna'
        Set-Content "$tmp\c.json" '{"sogliaNoti":"tanto"}'; Errore { Leggi-Config "$tmp\c.json" } 'deve essere un numero'
        Set-Content "$tmp\c.json" '{"comfyui":"no"}'; Errore { Leggi-Config "$tmp\c.json" } 'deve essere un blocco'
    }

    Prova 'la finestra cambia una voce sola, il resto del file resta uguale' {
        Set-Content "$tmp\m.json" '{"_nota":"mia","modo":"attiva","cartelleGiochi":["D:\\Giochi & Altro\\*","C:\\u0026strano\\*"],"bilanciamento":{"coreMinimi":0.7}}' -Encoding UTF8
        Scrivi-Voce "$tmp\m.json" 'modo' 'osserva'; Scrivi-Voce "$tmp\m.json" 'bilanciamento.attivo' $false; Scrivi-Voce "$tmp\m.json" 'potenza.profiloAfterburner' 1; Scrivi-Voce "$tmp\m.json" 'chiudiProgrammi' @('uno')
        $c = Leggi-Config "$tmp\m.json"; Uguale $c.modo 'osserva'; Uguale $c.bilanciamento.attivo $false; Uguale $c.bilanciamento.coreMinimi 0.7; Uguale $c.potenza.profiloAfterburner 1; Uguale ($c.chiudiProgrammi -join ',') 'uno'
        Uguale $c.cartelleGiochi[0] 'D:\Giochi & Altro\*'; Uguale $c.cartelleGiochi[1] 'C:\u0026strano\*'; Vero ((Get-Content "$tmp\m.json" -Raw) -like '*"mia"*') 'commento perso'
        Scrivi-Voce "$tmp\m.json" 'chiudiProgrammi' @(); Uguale (Leggi-Config "$tmp\m.json").chiudiProgrammi.Count 0
    }
    Prova 'un valore sbagliato non rovina il file' { $prima = Get-Content "$tmp\m.json" -Raw; Errore { Scrivi-Voce "$tmp\m.json" 'modo' 'turbo' } 'deve essere attiva'; Uguale (Get-Content "$tmp\m.json" -Raw) $prima; Uguale (Test-Path "$tmp\m.json.nuovo") $false }

    Prova 'le voci nuove della 5.1 si controllano' {
        Set-Content "$tmp\c.json" '{"obiettivo":"turbo"}'; Errore { Leggi-Config "$tmp\c.json" } 'deve essere fps, equilibrato o qualita'
        Set-Content "$tmp\c.json" '{"bilanciamento":{"coreConcessi":0}}'; Errore { Leggi-Config "$tmp\c.json" } 'deve essere almeno 1'
        Set-Content "$tmp\c.json" '{"bilanciamento":{"coreMinimi":0.7}}'; $c = Leggi-Config "$tmp\c.json"; Uguale $c.bilanciamento.limitaCore $true 'una configurazione vecchia resta valida'
    }

    'Riconoscimento'
    Prova 'riconosce le cartelle di giochi ed esclude gli strumenti' {
        Uguale (Percorso-Gioco 'F:\Libreria\steamapps\common\Doom\doom.exe') $true
        Uguale (Percorso-Gioco 'C:\XboxGames\Forza\Content\forza.exe') $true
        Uguale (Percorso-Gioco 'C:\Steam\steamapps\common\wallpaper_engine\wallpaper64.exe') $false
        Uguale (Percorso-Gioco 'C:\XboxGames\Forza\GameLauncher.exe') $false
        Uguale (Percorso-Gioco 'C:\Programmi\foto.exe') $false; Uguale (Percorso-Gioco $null) $false
    }

    Prova 'nome leggibile del gioco' { Uguale (Titolo-Gioco 'F:\L\steamapps\common\Gioco Bello\bin\gb-win64.exe' 'gb-win64') 'Gioco Bello'; Uguale (Titolo-Gioco 'D:\x\y.exe' 'y') 'y' }

    'Scheda video'
    Prova 'riconosce un profilo Afterburner applicato e uno perso' {
        $b = [Collections.Generic.List[byte]]::new(); $b.AddRange([BitConverter]::GetBytes(131072)); $b.AddRange([BitConverter]::GetBytes(40)); $b.AddRange([BitConverter]::GetBytes(0))
        foreach ($i in 0..39) { foreach ($x in (450 + $i * 10), (300 + $i * 50), $(if ($i -lt 30) { 100 } else { -80 })) { $b.AddRange([BitConverter]::GetBytes([single]$x)) } }
        $p = Sezione-Ini "[Startup]`r`nPowerLimit=45`r`n[Profile1]`r`nPowerLimit=100`r`nMemClkBoost=1000000`r`nVFCurve=$([BitConverter]::ToString($b.ToArray()).Replace('-', ''))`r`n[Profile2]`r`nPowerLimit=80" 'Profile1'
        Uguale $p.PowerLimit 100; $c = @(Scostamenti-Curva $p.VFCurve); Uguale $c.Count 40; Uguale $c[0] 100; Uguale $c[39] -80
        $vivo = [pscustomobject]@{ Potenza = 100; Core = 0; Memoria = 1000; Curva = @($c) }; Uguale @(Differenze-Profilo $p $vivo).Count 0
        $vivo.Curva = @($c | ForEach-Object { $_ + 15 }); Uguale @(Differenze-Profilo $p $vivo).Count 0 'un gradino si tollera'
        $vivo.Curva = @(0) * 40; $vivo.Potenza = 45; $d = @(Differenze-Profilo $p $vivo); Uguale $d.Count 2; Vero ("$d" -like '*45% invece di 100%*curva diversa*') "$d"
    }

    'Memoria video'
    $mod = @([pscustomobject]@{ Nome = 'piccolo'; GB = 2 }, [pscustomobject]@{ Nome = 'grande'; GB = 7 })
    Prova 'senza dati sul gioco toglie tutti i modelli' { Uguale (@(Scegli-Modelli $mod 12 10 $null 1).Nome -join ',') 'piccolo,grande' }
    Prova 'toglie solo il più grande se basta' { Uguale (@(Scegli-Modelli $mod 12 9.5 6 1).Nome -join ',') 'grande' }
    Prova 'non toglie niente se il gioco ci sta già' { Uguale @(Scegli-Modelli $mod 24 9.5 6 1).Count 0 }
    Prova 'toglie tutto se non basta comunque' { Uguale @(Scegli-Modelli $mod 12 10 20 1).Count 2 }
    Prova 'impara quanto serve a un gioco dopo due partite' {
        Uguale (Serve-Al-Gioco 'doom') ''; Impara-Memoria (Finto-Gioco 'doom'); Uguale (Serve-Al-Gioco 'doom') ''
        $g = Finto-Gioco 'doom'; $g.PiccoGB = 7.2; Impara-Memoria $g; Uguale (Serve-Al-Gioco 'doom') 7.2
        $g.ModelliRimasti = $true; $g.PiccoGB = 11; Impara-Memoria $g; Uguale (Serve-Al-Gioco 'doom') 7.2 'non deve imparare con modelli rimasti'
    }
    Prova 'Ollama: chiede di togliere ogni modello caricato' {
        $s = Finto-Server @{ '/api/ps' = '{"models":[{"name":"a:1b","size_vram":2147483648},{"name":"b:7b","size_vram":7516192768}]}' }
        $Cfg.ollama.indirizzo = "http://127.0.0.1:$($s.Porta)"; Svuota-Ollama (Finto-Gioco)
        $v = @($s.Visto | Where-Object { $_ -like '/api/generate*' }); Uguale $v.Count 2; Vero ($v[0] -match '"keep_alive":\s*0' -and "$v" -match 'a:1b' -and "$v" -match 'b:7b') "$v"; $s.Ascolto.Stop()
    }
    Prova 'Ollama spento: una riga sola nel registro' {
        $script:OllamaMuto = $false; $Cfg.ollama.indirizzo = 'http://127.0.0.1:9'; Svuota-Ollama (Finto-Gioco); Svuota-Ollama (Finto-Gioco)
        Uguale @(Get-Content $FileLog -Encoding UTF8 | Where-Object { $_ -like '*Ollama: spento*' }).Count 1
    }
    Prova 'ComfyUI libero: libera la memoria una volta sola' {
        $s = Finto-Server @{ '/queue' = '{"queue_running":[],"queue_pending":[]}' }; $Cfg.comfyui.porta = $s.Porta; $script:ComfyLiberato = $false; Svuota-ComfyUI; Svuota-ComfyUI
        Uguale @($s.Visto | Where-Object { $_ -like '/free*unload_models*' }).Count 1; $s.Ascolto.Stop()
    }
    Prova 'ComfyUI al lavoro: non lo disturba' {
        $s = Finto-Server @{ '/queue' = '{"queue_running":[[1,"x"]],"queue_pending":[]}' }; $Cfg.comfyui.porta = $s.Porta; $script:ComfyLiberato = $false; Svuota-ComfyUI
        Uguale @($s.Visto | Where-Object { $_ -like '/free*' }).Count 0; $s.Ascolto.Stop()
    }
    Prova 'ComfyUI «chiudi»: mai un programma con un altro percorso' {
        $s = Finto-Server @{ '/queue' = '{"queue_running":[],"queue_pending":[]}' }; $Cfg.comfyui.porta = $s.Porta; $Cfg.comfyui.azione = 'chiudi'; $Cfg.comfyui.percorso = 'C:\ComfyUI\*'; $script:ComfyLiberato = $false
        Svuota-ComfyUI; $s.Ascolto.Stop(); Vero (Get-Content $FileLog -Encoding UTF8 | Where-Object { $_ -like '*NON chiuso*' }) 'manca la riga nel registro'
    }

    'Processore'
    $gx = [pscustomobject]@{ Id = 10 }; $cb = @{ cpuTotaleMinima = 50; coreMinimi = 0.5; proteggi = @('mio*') }
    $a = Foto @(@(10, 1, 'gioco', 'C:\G\gioco.exe', 0), @(20, 1, 'zip', 'C:\z.exe', 0), @(30, 10, 'figlio', 'C:\x.exe', 0), @(40, 1, 'discord', 'C:\d.exe', 0), @(50, 1, 'aiuto', 'C:\G\bin\aiuto.exe', 0), @(60, 1, 'miotool', 'C:\m.exe', 0), @(70, 1, 'calmo', 'C:\c.exe', 0))
    $b = Foto @(@(10, 1, 'gioco', 'C:\G\gioco.exe', 40), @(20, 1, 'zip', 'C:\z.exe', 20), @(30, 10, 'figlio', 'C:\x.exe', 10), @(40, 1, 'discord', 'C:\d.exe', 10), @(50, 1, 'aiuto', 'C:\G\bin\aiuto.exe', 10), @(60, 1, 'miotool', 'C:\m.exe', 10), @(70, 1, 'calmo', 'C:\c.exe', 1))
    Prova 'frena solo chi disturba: non il gioco, la sua famiglia e i protetti' { Uguale (@(Scegli-Disturbatori $a $b 10 16 $gx $cb).Nome -join ',') 'zip' }
    Prova 'processore scarico: non tocca nessuno' { Uguale @(Scegli-Disturbatori $a $b 10 64 $gx $cb).Count 0 }
    Prova 'tanti processi piccoli dello stesso programma contano insieme' {
        $a2 = $a.Clone(); $b2 = $b.Clone(); foreach ($i in 101..104) { $a2[$i] = [pscustomobject]@{ Id = $i; Padre = 1; Nome = 'cc'; Percorso = 'C:\cc.exe'; Secondi = 0 }; $b2[$i] = [pscustomobject]@{ Id = $i; Padre = 1; Nome = 'cc'; Percorso = 'C:\cc.exe'; Secondi = 2 } }
        $r = @(Scegli-Disturbatori $a2 $b2 10 16 $gx $cb | Where-Object Nome -eq 'cc'); Uguale $r.Count 1; Uguale $r[0].Ids.Count 4; Uguale ([math]::Round($r[0].Core * 10)) 8
    }
    Prova 'chi è già frenato non viene liberato solo perché il processore si è scaricato' {
        Uguale (@(Scegli-Disturbatori $a $b 10 64 $gx $cb @('zip')).Nome -join ',') 'zip'
        $b3 = $b.Clone(); $b3[20] = [pscustomobject]@{ Id = 20; Padre = 1; Nome = 'zip'; Percorso = 'C:\z.exe'; Secondi = 1 }; Uguale @(Scegli-Disturbatori $a $b3 10 64 $gx $cb @('zip')).Count 0 'quando si calma lui, sì'
    }
    Prova 'i core concessi sono gli ultimi, e al gioco ne restano almeno 4' {
        Uguale ('{0:X}' -f (Maschera-Core 8 16 2)) 'F000'; Uguale ('{0:X}' -f (Maschera-Core 6 12 2)) 'F00'; Uguale ('{0:X}' -f (Maschera-Core 8 8 2)) 'C0'
        Uguale ('{0:X}' -f (Maschera-Core 24 32 2)) 'C0000000' 'core di due tipi'; Uguale (Maschera-Core 4 8 2) 0; Uguale (Maschera-Core 6 12 3) 0; Uguale (Maschera-Core 32 64 2) 0
    }
    Prova 'il limite di core si applica, passa ai figli e si toglie da tutti' {
        & {
            $un = [long]1; function Maschera-Limite { $un }   # vale anche sui server di GitHub, che hanno pochi core
            $bat = "$tmp\padrec.vbs"; Copy-Item "$env:WINDIR\System32\wscript.exe" "$tmp\padrec$PID.exe"; Copy-Item "$env:WINDIR\System32\ping.exe" "$tmp\figlioc$PID.exe"
            Set-Content $bat "WScript.Sleep 2500: CreateObject(`"WScript.Shell`").Run `"$tmp\figlioc$PID.exe -n 60 127.0.0.1`", 0, False: WScript.Sleep 60000"
            $p = Start-Process "$tmp\padrec$PID.exe" "`"$bat`"" -PassThru -WindowStyle Hidden; $tutti = [long]([math]::Pow(2, [Environment]::ProcessorCount) - 1)
            $core = { param($id) [long](Get-Process -Id $id).ProcessorAffinity }
            try {
                Salva-Stato @{}; $e = @([pscustomobject]@{ Id = $p.Id; Nome = "padrec$PID" }); Uguale @(Limita-Core $e 'capo').Count 1; Uguale (& $core $p.Id) 1; Uguale @(Limita-Core $e 'capo').Count 0 'una volta sola'
                Aspetta { Get-Process "figlioc$PID" -ErrorAction SilentlyContinue } 15 'programma figlio'; $f = Get-Process "figlioc$PID"; Uguale (& $core $f.Id) 1 'ereditato'
                Adotta-Core (Foto-Processi); $s = Leggi-Stato; Uguale $s.core.Count 2; Uguale $s.core[1].capo 'capo'
                Rimetti-Core { $_.capo -eq 'altro' }; Uguale (& $core $p.Id) 1 'altro programma:'; $n = 'capo'; Rimetti-Core { $_.capo -eq $n }; Uguale (& $core $p.Id) $tutti; Uguale (& $core $f.Id) $tutti; Uguale (Leggi-Stato).core.Count 0
                $p.ProcessorAffinity = [IntPtr]2; Uguale @(Limita-Core $e 'capo').Count 0 'core scelti dall''utente'; Uguale (& $core $p.Id) 2
            } finally { Stop-Process -Id $p.Id -Force; Get-Process "figlioc$PID" -ErrorAction SilentlyContinue | Stop-Process -Force; Remove-Item $FileStato -ErrorAction SilentlyContinue }
        }
    }
    Prova 'le priorità cambiano e tornano com''erano' {
        $p = Start-Process ping.exe '-n 60 127.0.0.1' -WindowStyle Hidden -PassThru
        try {
            $p.PriorityClass = 'Normal'   # sui server di GitHub i programmi nascono già a priorità ridotta
            Salva-Stato @{ contenitori = @(); priorita = @() }
            Uguale (Cambia-Priorita $p.Id 'altro-nome' 'BelowNormal') $false; Uguale (Cambia-Priorita $p.Id $p.ProcessName 'BelowNormal') $true
            Uguale (Get-Process -Id $p.Id).PriorityClass 'BelowNormal'; Uguale @((Leggi-Stato).priorita).Count 1
            Rimetti-Priorita; Uguale (Get-Process -Id $p.Id).PriorityClass 'Normal'; Uguale @((Leggi-Stato).priorita).Count 0
        } finally { Stop-Process -Id $p.Id; Remove-Item $FileStato }
    }

    Prova 'elenchi vuoti nella configurazione: nessun errore' { $Cfg.rallentaSempre = @(); Rallenta-Fissi; Alleggerisci-Ram; Ferma-Contenitori }

    Prova 'dopo il gioco: solo programmi dell''utente, mai gioco, Windows, protetti o altri utenti' {
        $f = @{}; foreach ($r in @(@(10, 1, 1, 'gioco', 'C:\G\gioco.exe'), @(20, 1, 1, 'editor', 'C:\e.exe'), @(30, 10, 1, 'figlio', 'C:\x.exe'), @(1, 0, 1, 'avviatore', 'C:\a.exe'), @(40, 2, 1, 'discord', 'C:\d.exe'), @(50, 2, 1, 'servizio', "$env:WINDIR\System32\s.exe"), @(60, 2, 0, 'altro', 'C:\o.exe'), @(70, 2, 1, 'aiuto', 'C:\G\bin\aiuto.exe'), @(80, 2, 1, 'SuperLauncher', 'C:\l.exe'), @(90, 2, 1, 'secondo', 'D:\steamapps\common\B\b.exe'), @(95, 2, 1, 'senza', $null))) { $f[$r[0]] = [pscustomobject]@{ Id = $r[0]; Padre = $r[1]; Sessione = $r[2]; Nome = $r[3]; Percorso = $r[4] } }
        Uguale (@(Scegli-Sfondo $f 10 1).Nome -join ',') 'editor'
    }
    Prova 'chi nasce da un programma rallentato torna normale alla fine' {
        $bat = "$tmp\padre.vbs"; Set-Content $bat 'WScript.Sleep 2500: CreateObject("WScript.Shell").Run "ping.exe -n 60 127.0.0.1", 0, False: WScript.Sleep 60000'
        Copy-Item "$env:WINDIR\System32\wscript.exe" "$tmp\padre$PID.exe"; Copy-Item "$env:WINDIR\System32\ping.exe" "$tmp\figlio$PID.exe"; (Get-Content $bat) -replace 'ping.exe', "$tmp\figlio$PID.exe" | Set-Content $bat
        $p = Start-Process "$tmp\padre$PID.exe" "`"$bat`"" -PassThru -WindowStyle Hidden
        try {
            $p.PriorityClass = 'Normal'; Salva-Stato @{ contenitori = @(); priorita = @() }; Uguale (Cambia-Priorita $p.Id "padre$PID" 'BelowNormal') $true
            Aspetta { Get-Process "figlio$PID" -ErrorAction SilentlyContinue } 15 'programma figlio'; $f = Get-Process "figlio$PID"; Uguale $f.PriorityClass 'BelowNormal' 'ereditata'
            Adotta-Figli (Foto-Processi); Uguale @((Leggi-Stato).priorita).Count 2; Rimetti-Priorita; Uguale (Get-Process -Id $f.Id).PriorityClass 'Normal'; Uguale (Get-Process -Id $p.Id).PriorityClass 'Normal'
        } finally { Stop-Process -Id $p.Id -Force; Get-Process "figlio$PID" -ErrorAction SilentlyContinue | Stop-Process -Force; Remove-Item $FileStato -ErrorAction SilentlyContinue }
    }
    Prova 'i comandi esterni danno testo e codice, senza bloccarsi' {
        Uguale (Comando "$env:WINDIR\System32\cmd.exe" '/c echo ciao& exit 3') 'ciao'; Uguale $Codice 3; Uguale "$(Comando 'non-esiste.exe' '')" ''; Uguale $Codice -1
        $t = Get-Date; $null = Comando "$env:WINDIR\System32\ping.exe" '-n 20 127.0.0.1' 1; Uguale $Codice -1; Vero (((Get-Date) - $t).TotalSeconds -lt 5) 'non si è fermato'
    }
    Prova 'il piano energetico cambia e torna com''era' {
        & {
            $script:piano = '11111111-1111-1111-1111-111111111111'
            function Comando($f, $a) { $script:Codice = 0; if ($a -match '/setactive (.+)') { $script:piano = $Matches[1] } else { "GUID: $($script:piano)  (x)" } }
            $Cfg.pianoEnergia = '22222222-2222-2222-2222-222222222222'; Cambia-Piano; Uguale $script:piano $Cfg.pianoEnergia; Cambia-Piano; Uguale (Leggi-Stato).piano '11111111-1111-1111-1111-111111111111'
            Rimetti-Piano; Uguale $script:piano '11111111-1111-1111-1111-111111111111'; Uguale (Leggi-Stato).piano ''; $Cfg.pianoEnergia = ''; Remove-Item $FileStato
        }
    }
    Prova 'chiude solo con le buone e riapre dopo' {
        $n = "ostinato$PID"; Copy-Item "$env:WINDIR\System32\ping.exe" "$tmp\$n.exe"; $p = Start-Process "$tmp\$n.exe" '-n 60 127.0.0.1' -WindowStyle Hidden -PassThru
        try {
            $Cfg.chiudiProgrammi = @($n, 'discord'); Chiudi-Programmi; Vero (Get-Process -Id $p.Id -ErrorAction SilentlyContinue) 'chiuso a forza'; Uguale @((Leggi-Stato).programmi).Count 0
            Stop-Process -Id $p.Id; $p.WaitForExit(); Salva-Stato @{ programmi = @("$tmp\$n.exe") }; Riapri-Programmi; Vero ((Get-Content $FileLog -Encoding UTF8) -like "*Riaperto $n*") 'non riaperto'; Uguale @((Leggi-Stato).programmi).Count 0
        } finally { $Cfg.chiudiProgrammi = @(); Get-Process $n -ErrorAction SilentlyContinue | Stop-Process -Force; Remove-Item $FileStato -ErrorAction SilentlyContinue }
    }
    Prova 'il controllo del PC legge e non dà errori' { $r = @(Controlli-PC); Vero ($r.Count -ge 4) "solo $($r.Count) voci"; Uguale @($r | Where-Object { $_.Esito -notin 'ok', 'attenzione', 'info' -or -not $_.Testo }).Count 0 }

    'Dischi USB'
    Prova 'conta scollegamenti ed errori solo del disco giusto' {
        & {
            $ora = Get-Date
            function Collegamento-Usb($n) { "USB\DISCO$n" }
            function Eventi-Scollegamento($dal) { foreach ($x in 1, 1, 2) { [pscustomobject]@{ Ora = $ora.AddHours(-$x); Dispositivo = "USB\DISCO$x" } } }
            function Eventi-Disco($dal) { [pscustomobject]@{ Ora = $ora; Numero = 1 }; [pscustomobject]@{ Ora = $ora; Numero = 7 } }
            $d = @([pscustomobject]@{ Lettera = 'X'; Numero = 1; Nome = 'Uno' }, [pscustomobject]@{ Lettera = 'Y'; Numero = 3; Nome = 'Tre' })
            $r = @(Problemi-Dischi $d); Uguale $r[0].Scollegamenti 2; Uguale $r[0].Errori 1; Uguale $r[0].Ultimo $ora; Uguale $r[1].Scollegamenti 0; Uguale $r[1].Errori 0
            Vero ((Testo-Disco $r[0]) -like 'Uno (X:) si è scollegato 2 volte e ha dato un errore*') (Testo-Disco $r[0])
            function Dischi-Usb { $d }; $script:Fatto = @{}; $script:avvisi = 0; function Avvisa($t) { $script:avvisi++ }
            $g = [pscustomobject]@{ Percorso = 'X:\Giochi\a.exe' }; Controlla-Disco $g; Controlla-Disco $g; Uguale $script:avvisi 1 'avvisa una volta per problema'; Uguale $script:Fatto.disco.Esito 'attenzione'
            $script:Fatto = @{}; Controlla-Disco ([pscustomobject]@{ Percorso = 'Y:\a.exe' }); Uguale $script:Fatto.disco.Esito 'ok'; $script:Fatto = @{}; Controlla-Disco ([pscustomobject]@{ Percorso = 'C:\a.exe' }); Uguale $script:Fatto.Count 0
        }
    }

    'Schermo e NVIDIA'
    $nvs = { param($v, $l, $vrr = 1) @{ $NvGsync = 1; $NvVrr = $vrr; $NvVSync = $v; $NvLimite = $l } }
    Prova 'avvisa di limiti di FPS e di G-Sync che non lavora' {
        $u = [pscustomobject]@{ Titolo = 'Corse'; Presentazione = 'Composed: Flip' }
        $r = @(Avvisi-Schermo 240 (& $nvs $VSyncNo 237) $true 120 $u); Uguale (@($r | Where-Object Esito -eq 'attenzione').Nome -join ',') 'G-Sync,Limite di FPS'; Vero ("$($r.Testo)" -like '*RivaTuner ferma i giochi a 120 FPS*') "$($r.Testo)"; Vero ($r.Nome -contains 'V-Sync con G-Sync') 'manca V-Sync'
        $r = @(Avvisi-Schermo 240 (& $nvs $VSyncNo 237) $true 0 $null); Uguale ($r.Nome -join ',') 'MPO,V-Sync con G-Sync'; Uguale @($r | Where-Object Esito -eq 'attenzione').Count 0
        $u.Presentazione = 'Hardware Composed: Independent Flip'; $r = @(Avvisi-Schermo 144 (& $nvs $VSyncSi 138) $false 0 $u); Uguale $r.Count 1; Uguale $r[0].Esito 'ok'
        $u.Presentazione = 'Composed: Flip'; Uguale (@(Avvisi-Schermo 144 (& $nvs $VSyncSi 0 2) $false 0 $u).Esito -join ',') 'ok' 'G-Sync anche in finestra'; Uguale (@(Avvisi-Schermo 60 $null $true 0 $u).Esito -join ',') 'ok' 'senza NVIDIA'
    }
    Prova 'consigli NVIDIA: tre obiettivi, e «va bene così» quando è già giusto' {
        $r = @(Consigli-Nvidia (& $nvs $VSyncNo 237) 240); Uguale (@($r.Obiettivo | Sort-Object -Unique) -join ',') 'equilibrato,fps,qualita'; Uguale @($r | Where-Object { $_.Esito -notin 'ok', 'info' -or -not $_.Testo -or $_.Testo -match 'particolare' }).Count 0
        $v = { param($o, $n) ($r | Where-Object { $_.Obiettivo -eq $o -and $_.Nome -eq $n }) }
        Uguale (& $v 'fps' 'Sincronizzazione verticale').Esito 'ok'; Uguale (& $v 'equilibrato' 'Sincronizzazione verticale').Esito 'info'; Uguale (& $v 'fps' 'Frequenza fotogrammi massima').Esito 'info'
        $r = @(Consigli-Nvidia (& $nvs $VSyncSi 138) 144); Uguale (& $v 'equilibrato' 'Frequenza fotogrammi massima').Esito 'ok'; Uguale (& $v 'equilibrato' 'Sincronizzazione verticale').Esito 'ok'
        $r = @(Consigli-Nvidia (& $nvs $VSyncSi 0) 144); Vero ((& $v 'equilibrato' 'Frequenza fotogrammi massima').Testo -like '*circa 138 FPS*') (& $v 'equilibrato' 'Frequenza fotogrammi massima').Testo
    }
    Prova 'la lettura del driver non dà errori, con o senza scheda NVIDIA' { $n = Leggi-Nvidia; Vero ($null -eq $n -or $n -is [hashtable]) "$n" }

    'Fotogrammi e confronto'
    Prova 'FPS, 1% low e scatti giusti su dati noti' {
        $r = @('Application,SwapChainAddress,MsBetweenPresents') + @(1..990 | ForEach-Object { 'g.exe,0x1,10.0' }) + @(1..10 | ForEach-Object { 'g.exe,0x1,50.0' }) + @(1..5 | ForEach-Object { 'g.exe,0x2,500' }) + 'g.exe,0x1,NA', 'g.exe,0x1'
        Set-Content "$tmp\f.csv" $r; $f = @(Leggi-Fotogrammi "$tmp\f.csv"); Uguale $f.Count 1000; $c = Conti-Fotogrammi $f
        Uguale ([math]::Round($c.Fps, 1).ToString([cultureinfo]::InvariantCulture)) '96.2'; Uguale $c.Low1 20; Uguale $c.PeggioreMs 50; Vero ([math]::Abs($c.ScattiAlMinuto - 57.69) -lt 0.02) $c.ScattiAlMinuto
    }
    Prova 'riconosce come le immagini arrivano allo schermo' {
        Set-Content "$tmp\f.csv" (@('Application,SwapChainAddress,PresentMode,MsBetweenPresents') + @(1..20 | ForEach-Object { 'g.exe,0x1,Composed: Flip,10.0' }) + @(1..5 | ForEach-Object { 'g.exe,0x1,Hardware: Independent Flip,10.0' }) + @(1..8 | ForEach-Object { 'g.exe,0x2,Hardware: Legacy Flip,10.0' }))
        Uguale @(Leggi-Fotogrammi "$tmp\f.csv").Count 25; Uguale $script:Presentazione 'Composed: Flip'
    }
    Prova 'troppo pochi fotogrammi: nessun numero inventato' { Uguale (Conti-Fotogrammi @(10, 10, 10)) ''; Uguale (Conti-Fotogrammi @()) '' }
    $riga = { param($g, $m, $l) [pscustomobject]@{ Inizio = '2026-01-01 21:00'; Gioco = $g; Modo = $m; Minuti = '30'; FpsMedi = '100'; Fps1Low = "$l"; ScattiAlMinuto = '1' } }
    Prova 'il confronto non promette più di quello che i dati dicono' {
        $x = @(70, 72, 74 | ForEach-Object { & $riga 'A' 'attiva' $_ }) + @(50, '52,5', 55 | ForEach-Object { & $riga 'A' 'osserva' $_ }) + @(70, 72, 60 | ForEach-Object { & $riga 'B' 'attiva' $_ }) + @(65, 66, 67 | ForEach-Object { & $riga 'B' 'osserva' $_ }) + @(& $riga 'C' 'attiva' 80)
        $e = @{}; Confronta-Partite $x | ForEach-Object { $e[$_.Gioco] = $_ }
        Uguale $e.A.Esito 'meglio in tutte le partite'; Uguale ([math]::Round($e.A.Differenza)) 37; Uguale $e.B.Esito 'nessuna differenza chiara'; Vero ($e.C.Esito -like 'servono 3 partite*') $e.C.Esito
    }
    Prova 'il file delle partite della versione 4 viene completato, non perso' {
        & $riga 'vecchio' 'attiva' 80 | Export-Csv $FilePartite -Delimiter ';' -NoTypeInformation -Encoding UTF8
        $g = Nuova-Partita ([pscustomobject]@{ Id = -5; Nome = 'nuovo'; Percorso = 'D:\steamapps\common\Nuovo Gioco\n.exe' }); $Cfg.notificaFine = $false; Finisci-Partita $g
        $p = @(Import-Csv $FilePartite -Delimiter ';'); Uguale $p.Count 2; Uguale $p[0].Titolo 'vecchio'; Uguale $p[0].Fps1Low 80; Uguale $p[1].Titolo 'Nuovo Gioco'; Vero ($p[0].PSObject.Properties['Presentazione']) 'manca la colonna nuova'; Remove-Item $FilePartite
    }
    Prova '«alterna» cambia modo a ogni partita dello stesso gioco' {
        $Cfg.modo = 'alterna'; Uguale (Scegli-Modo 'A') 'attiva'
        & $riga 'A' 'attiva' 80 | Export-Csv $FilePartite -Delimiter ';' -NoTypeInformation -Encoding UTF8; Uguale (Scegli-Modo 'A') 'osserva'; Uguale (Scegli-Modo 'B') 'attiva'; Remove-Item $FilePartite; $Cfg.modo = 'attiva'
    }

    }
    $exe = "$tmp\ModalitaGioco.exe"
    if ($Parte -eq 'programma') {
    'Programma'
    Prova 'si compila con quello che c''è in Windows, con la versione giusta' { $r = & "$qui\compila.ps1" -Uscita $exe; Vero (Test-Path $exe) "$r"; Uguale (Get-Item $exe).VersionInfo.FileVersion "$Versione.0"; Vero ($r -notmatch 'warning') "$r" }
    Prova 'tutte le pagine si disegnano, tema scuro e chiaro' {
        foreach ($t in '', ' --chiaro') { $p = Start-Process $exe "--foto `"$tmp\foto`"$t" -PassThru -RedirectStandardError "$tmp\foto.txt"; if (-not $p.WaitForExit(60000)) { $p.Kill(); throw 'bloccato' }; Uguale (Get-Content "$tmp\foto.txt" -Raw) '' 'errori' }
        Uguale @(Get-ChildItem "$tmp\foto\*.png" | Where-Object Length -gt 30000).Count 14
    }

    }
    if ($Parte -eq 'giro') {
        'Giro completo con un finto gioco'
        $null = & "$qui\compila.ps1" -Uscita $exe
        # Copie di ping con nomi unici, così le prove non scambiano altri programmi per i loro
        $nomeG = "fintogioco$PID"; $nomeF = "fintofondo$PID"; Copy-Item "$env:WINDIR\System32\ping.exe" "$tmp\$nomeG.exe"; Copy-Item "$env:WINDIR\System32\ping.exe" "$tmp\$nomeF.exe"
        $d = "$tmp\giro"; [void](New-Item -ItemType Directory $d)
        Set-Content "$d\config.json" "{`"intervalloSecondi`":1,`"attesaRipristino`":4,`"notificaFine`":false,`"sfondo`":{`"attivo`":false},`"ollama`":{`"indirizzo`":`"http://127.0.0.1:9`"},`"comfyui`":{`"azione`":`"niente`"},`"rallentaSempre`":[`"$nomeF`"],`"alleggerisciRam`":[`"$nomeF`"],`"potenza`":{`"controlla`":false}}"
        $avvia = { Start-Process $exe "--nascosto --prova $nomeG --dati `"$d`"" -PassThru }
        $fondo = Start-Process "$tmp\$nomeF.exe" '-n 300 127.0.0.1' -WindowStyle Hidden -PassThru; $fondo.PriorityClass = 'Normal'
        $reg = { Get-Content "$d\game-watch.log" -Encoding UTF8 -ErrorAction SilentlyContinue }
        $classe = { "$((Get-Process -Id $fondo.Id).PriorityClass)" }
        $w = $null; $g = $null
        try {
            Prova 'entra in gioco, aspetta e ripristina' {
                $g = Start-Process "$tmp\$nomeG.exe" '-n 300 127.0.0.1' -WindowStyle Hidden -PassThru; $script:w = & $avvia
                Aspetta { (& $classe) -eq 'Idle' } 40 'priorità abbassata'; Aspetta { (& $reg) -like '*RAM libera*' } 15 'RAM alleggerita'
                Stop-Process -Id $g.Id; Aspetta { Test-Path "$d\partite.csv" } 15 'rapporto'
                Uguale (& $classe) 'Idle' 'durante l''attesa resta tutto fermo:'; Aspetta { -not (Test-Path "$d\in-gioco.flag") } 15 'ripristino'; Uguale (& $classe) 'Normal'
                $r = @(Import-Csv "$d\partite.csv" -Delimiter ';'); Uguale $r.Count 1; Uguale $r[0].Gioco $nomeG; Uguale $r[0].Modo 'attiva'; Uguale $r[0].Titolo $nomeG
            }
            Prova 'gioco riavviato subito: non ripristina a metà' {
                $n = @((& $reg) -like '*Ripristino completato*').Count
                $g = Start-Process "$tmp\$nomeG.exe" '-n 300 127.0.0.1' -WindowStyle Hidden -PassThru; Aspetta { (& $classe) -eq 'Idle' } 15 'secondo ingresso'; Start-Sleep 1
                Stop-Process -Id $g.Id; Aspetta { @(Import-Csv "$d\partite.csv" -Delimiter ';').Count -eq 2 } 15 'secondo rapporto'
                $script:g = Start-Process "$tmp\$nomeG.exe" '-n 300 127.0.0.1' -WindowStyle Hidden -PassThru; Aspetta { @((& $reg) -like '*GIOCO rilevato*').Count -eq 3 } 10 'terzo ingresso'
                Start-Sleep 5; Uguale @((& $reg) -like '*Ripristino completato*').Count $n; Uguale (& $classe) 'Idle'
            }
            Prova 'programma interrotto a metà gioco: al riavvio rimette a posto' {
                Stop-Process -Id $script:w.Id -Force; Stop-Process -Id $script:g.Id; Vero (Test-Path "$d\in-gioco.flag") 'manca lo stato su disco'; Uguale (& $classe) 'Idle'
                $script:w = & $avvia; Aspetta { -not (Test-Path "$d\in-gioco.flag") } 40 'ripristino'; Uguale (& $classe) 'Normal'
            }
            Prova 'in sola osservazione non tocca niente' {
                Stop-Process -Id $script:w.Id -Force; (Get-Content "$d\config.json") -replace '^\{', '{"modo":"osserva",' | Set-Content "$d\config.json"; $script:w = & $avvia
                $script:g = Start-Process "$tmp\$nomeG.exe" '-n 300 127.0.0.1' -WindowStyle Hidden -PassThru; Aspetta { (& $reg) -like '*modo osserva*GIOCO*' -or (& $reg) -like '*GIOCO rilevato*modo osserva*' } 40 'ingresso'; Start-Sleep 3
                Uguale (& $classe) 'Normal'; Uguale (Test-Path "$d\in-gioco.flag") $false; Stop-Process -Id $script:g.Id; Aspetta { @(Import-Csv "$d\partite.csv" -Delimiter ';' | Where-Object Modo -eq 'osserva').Count -eq 1 } 15 'rapporto'
            }
            Prova 'nessun errore nel registro' { $e = @((& $reg) -like '* errore*'); Uguale $e.Count 0 ($e -join ' | ') }
        } finally { foreach ($p in $script:w, $script:g, $fondo) { if ($p) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }; Get-Process $nomeG -ErrorAction SilentlyContinue | Stop-Process -Force }
        if ($script:no) { 'Registro del giro:'; & $reg | ForEach-Object { "    $_" } }
    }
} finally { Start-Sleep -Milliseconds 500; Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
"`n$($script:ok) prove riuscite, $($script:no) fallite"
exit $script:no
