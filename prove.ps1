# Prove automatiche: usano solo una cartella temporanea, finti server e finti giochi. Non toccano l'installazione vera.
#   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\prove.ps1
# Le tre parti non dipendono l'una dall'altra: senza indicazioni girano insieme, ognuna con la sua cartella.
param([ValidateSet('tutte', 'funzioni', 'programma', 'giro')][string]$Parte = 'tutte')
$ErrorActionPreference = 'Stop'
$qui = $PSScriptRoot
if ($Parte -eq 'tutte') {
    $base = Join-Path ([IO.Path]::GetTempPath()) "playhush-esiti-$PID"; [void](New-Item -ItemType Directory -Force $base)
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
$tmp = Join-Path ([IO.Path]::GetTempPath()) "playhush-prove-$PID"
[void](New-Item -ItemType Directory -Force $tmp)
$script:ok = 0; $script:no = 0
function Prova($nome, [scriptblock]$corpo) { try { & $corpo; $script:ok++; "  ok   $nome" } catch { $script:no++; "  NO   $nome -> $($_.Exception.Message) (riga $($_.InvocationInfo.ScriptLineNumber))" } }
function Uguale($avuto, $atteso, $cosa = '') { if ("$avuto" -ne "$atteso") { throw "$cosa atteso «$atteso», avuto «$avuto»" } }
function Vero($x, $cosa) { if (-not $x) { throw $cosa } }
function Errore([scriptblock]$b, $testo) { try { & $b } catch { if ($_.Exception.Message -like "*$testo*") { return }; throw "errore diverso: $($_.Exception.Message)" }; throw "doveva dare errore: $testo" }
function Aspetta([scriptblock]$cond, $secondi, $cosa) { $f = (Get-Date).AddSeconds($secondi); while ((Get-Date) -lt $f) { if (& $cond) { return }; Start-Sleep -Milliseconds 300 }; throw "tempo scaduto: $cosa" }

. "$qui\motore.ps1"; . "$qui\controllo.ps1"
$Dati = $tmp; $FileLog = "$tmp\log.txt"; $FilePartite = "$tmp\partite.csv"; $FileStato = "$tmp\in-gioco.flag"; $FileMemorie = "$tmp\memoria.json"; $FileNvidia = "$tmp\nvidia-prima.json"; $Prova = ''
$Cfg = Config-Base; $script:Cartelle = Trova-CartelleGiochi
if ($Parte -eq 'funzioni') {
    Add-Type -Path "$qui\src\Nvidia.cs"; Add-Type -Path "$qui\src\Vedetta.cs"; Add-Type -Path "$qui\src\Processore.cs"
    # Finti lettori della memoria video: driver nuovo, driver vecchio senza la v2, v2 che risponde con un errore
    Add-Type -TypeDefinition ([IO.File]::ReadAllText("$qui\src\Scheda.cs") + @'
namespace PlayHush { public static class FintaScheda {
    public static int Volte;
    static int Nuova(System.IntPtr h, out ulong t, out ulong u) { Volte++; t = 12000; u = 2700; return 0; }
    static int Manca(System.IntPtr h, out ulong t, out ulong u) { Volte++; throw new System.EntryPointNotFoundException(); }
    static int Rotta(System.IntPtr h, out ulong t, out ulong u) { Volte++; t = 1; u = 1; return 3; }
    static int Vecchia(System.IntPtr h, out ulong t, out ulong u) { t = 12000; u = 2985; return 0; }
    public static string Leggi(string v2, bool ancheV1, int giri) {
        Volte = 0; bool senza = false, ok = false; ulong t = 0, u = 0;
        for (int i = 0; i < giri; i++) ok = Schede.Memoria(System.IntPtr.Zero, v2 == "nuova" ? Nuova : v2 == "manca" ? (Schede.LettoreMemoria)Manca : Rotta, ancheV1 ? (Schede.LettoreMemoria)Vecchia : Rotta, ref senza, out t, out u);
        return ok ? u + " in " + Volte : "niente";
    } } }
'@)
}
Add-Type -Path "$qui\src\Chiusura.cs"
# Il registro vero, più due aiuti per le prove: lasciare un file dopo un attimo e scrivere da più fili insieme
Add-Type -TypeDefinition ([IO.File]::ReadAllText("$qui\src\Registro.cs") + @'
namespace PlayHush { public static class ProvaRegistro {
    public static int Perse;
    public static void Lascia(System.IDisposable d, int ms) { new System.Threading.Thread(delegate() { System.Threading.Thread.Sleep(ms); d.Dispose(); }).Start(); }
    public static System.Threading.Thread[] Parti(string file, int fili, int righe) {
        Perse = 0; var t = new System.Threading.Thread[fili];
        for (int i = 0; i < fili; i++) { int n = i; t[i] = new System.Threading.Thread(delegate() { for (int j = 0; j < righe; j++) if (!Registro.Scrivi(file, "filo " + n + " riga " + j + " " + new string('x', 200))) System.Threading.Interlocked.Increment(ref Perse); }); t[i].Start(); }
        return t;
    } } }
'@)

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
    $impegno = { param($pct, $paging) [pscustomobject]@{ Libera = 8; ImpegnataGB = [math]::Round(61.3 * $pct / 100, 1); MassimoGB = 61.3; Impegno = $pct; PagingGB = $paging } }
    $passo = { param($b, $a, $nota = '', $fr = 'processore', $min = 30, $veri = '') [pscustomobject]@{ Gioco = 'A'; Minuti = "$min"; FpsMedi = '90'; FpsVeri = "$veri"; FpsBassi = "$b"; FpsAlti = "$a"; Freno = $fr; Nota = $nota } }
    $ibridoL = @(0..7 | ForEach-Object { [pscustomobject]@{ Maschera = [long][math]::Pow(2, $_); Classe = [int]($_ -lt 4); L3 = 36 } }); $x3dL = @(0..7 | ForEach-Object { [pscustomobject]@{ Maschera = [long][math]::Pow(2, $_); Classe = 0; L3 = $(if ($_ -lt 4) { 96 } else { 32 }) } })
    $vramPiena = @([pscustomobject]@{ Titolo = 'X'; Freno = 'memoria video' })
    'Lingua'
    Prova 'ogni riga degli interventi ha il nome in inglese' {
        $nomi = @([regex]::Matches([IO.File]::ReadAllText("$qui\src\Finestra.cs"), 'metti\("\w+", "([^"]+)"') | ForEach-Object { $_.Groups[1].Value }); $inglese = @(Get-Content "$qui\src\Inglese.txt" -Encoding UTF8)
        Vero ($nomi.Count -ge 9 -and $nomi -contains 'Schermo' -and $nomi -contains 'Disco del gioco') "righe trovate: $($nomi -join ', ')"
        foreach ($n in $nomi) { Vero ($inglese -like "$n => *") "manca in Inglese.txt: $n" }
    }
    Prova 'ogni testo del motore ha la sua versione inglese' {
        Add-Type -Path "$qui\src\Lingua.cs"; $L = [PlayHush.Lingua]; $L::Carica([IO.File]::ReadAllText("$qui\src\Inglese.txt")); $L::Scegli('en')
        try {
            $modello = { param($a) if ($a -is [Management.Automation.Language.StringConstantExpressionAst]) { return $a.Value }
                $t = $a.Extent.Text; $b = $a.Extent.StartOffset; $pos = 0; $o = ''; foreach ($e in $a.NestedExpressions) { $o += $t.Substring($pos, $e.Extent.StartOffset - $b - $pos) + '7'; $pos = $e.Extent.EndOffset - $b }; ($o + $t.Substring($pos)).Trim('"') -replace '`"', '"' }
            foreach ($f in 'motore.ps1', 'controllo.ps1', 'ciclo.ps1') {
                $albero = [Management.Automation.Language.Parser]::ParseFile("$qui\$f", [ref]$null, [ref]$null)
                # Le frasi con un pezzo facoltativo attaccato si provano più sotto, già composte. Quello che si legge: primo testo di chi scrive nel registro, avvisa, segna o si ferma con un errore
                $dice = $albero.FindAll({ param($a) ($a -is [Management.Automation.Language.CommandAst] -and "$($a.CommandElements[0])" -in 'Scrivi', 'Avvisa', 'Notifica', 'Segna', '$e', '$r') -or $a -is [Management.Automation.Language.ThrowStatementAst] }, $true)
                foreach ($c in $dice) { $parti = if ($c -is [Management.Automation.Language.CommandAst]) { $c.CommandElements | Select-Object -Skip 1 } else { $c.Pipeline.PipelineElements.Expression }
                    foreach ($x in $parti) { if ($x -is [Management.Automation.Language.ExpandableStringExpressionAst] -or $x -is [Management.Automation.Language.StringConstantExpressionAst]) { $t = & $modello $x; if ($t -match '[a-zà-ù]{3} \S*[a-zà-ù]{2}' -and $t -notmatch '\p{L}7|^7 i giochi') { [void]$L::T($t) } } } }
            }
            # E quello che nasce mettendo insieme più pezzi
            $nv = @{ $NvVSync = $VSyncNo; $NvGsync = 1; $NvVrr = 1; $NvLatenza = 1; $NvCache = 1024; $NvTexture = 20; $NvPotenza = 1; $NvDlss = 1 }
            $r = @(Consigli-Nvidia $nv 144; Consigli-Nvidia @{} 60; Avvisi-Schermo 240 $nv $true 120 ([pscustomobject]@{ Titolo = 'X'; Presentazione = 'Composed: Flip' })); foreach ($x in $r) { foreach ($k in 'Nome', 'Testo', 'Ora', 'Dopo') { [void]$L::T("$($x.$k)") } }
            foreach ($n in 'scheda video', 'processore', 'memoria video', 'misto', 'limite 60', 'limite 120 RivaTuner', 'limite 120 nel Pannello NVIDIA', 'limite 144 dello schermo', 'limite 60 nel profilo NVIDIA del gioco', 'limite 60 nel profilo RivaTuner del gioco') { $s = Spiega-Freno ([pscustomobject]@{ Freno = $n }); [void]$L::T($s.Nome); [void]$L::T($s.Testo) }
            foreach ($x in @(Righe-Partita ([pscustomobject]@{ FpsMedi = 90.5; Fps1Low = 60; FpsVeri = 45; ScattiAlMinuto = 1.5; FotogrammaPeggioreMs = 40; WattMedi = 100; OccupazioneVideo = 90; LimiteWattMinimo = 220; GradiMassimi = 60; RamLiberaMinimaGB = 3; MemoriaVideoMassimaGB = 9; RamPiena = 'a 1 GB'; Controller = '21:07'; MemoriaImpegnataMassima = 96; Overlay = 'overlay NVIDIA'; FpsBassi = 62; FpsAlti = 118 }))) { [void]$L::T($x) }
            foreach ($x in 'Bilanciamento: a 1 usava 3 thread, ora cede il passo al gioco', 'Bilanciamento: a 1 usava 3 thread, ora cede il passo al gioco e resta su 2 core') { [void]$L::T($x) }
            [void]$L::T((Testo-Disco ([pscustomobject]@{ Nome = 'X'; Lettera = 'X'; Scollegamenti = 1; Errori = 3; Ultimo = Get-Date })))
            foreach ($x in 1, 4) { [void]$L::T((Testo-Disco ([pscustomobject]@{ Nome = 'X'; Lettera = 'X'; Scollegamenti = 1; Errori = 0; Ultimo = Get-Date; Rientro = $x }))) }
            foreach ($x in @{ N = 'NVDisplay.Container'; G = 6.2 }, @{ N = 'nvcontainer'; G = 3 }, @{ N = 'nvcontainer'; G = 0.01 }) { [void]$L::T((Voce-Scritture @([pscustomobject]@{ Nome = $x.N; GBOra = $x.G }) '621.47').Testo) }
            foreach ($x in 'video', 'blu', 'hardware', 'corretto', 'spento', 'memoria') { $s = Voci-Stabilita @([pscustomobject]@{ Tipo = $x; Ora = Get-Date }); [void]$L::T($s.Nome); [void]$L::T($s.Testo) }; foreach ($s in @(Voci-Stabilita @())) { [void]$L::T($s.Nome); [void]$L::T($s.Testo) }
            foreach ($s in (Voci-Stabilita @([pscustomobject]@{ Tipo = 'memoria'; Ora = Get-Date; Chi = 'X' })), (Voce-Impegno (& $impegno 95 24) $true), (Voce-Impegno (& $impegno 95 0) $true), (Voce-Impegno (& $impegno 40 0) $false), (Voce-Hags 0 'GeForce RTX 4070' 12 @()), (Voce-Hags 1 'GeForce RTX 4060' 8 $vramPiena), (Voce-Hags 1 'GeForce RTX 3060 Ti' 8 $vramPiena)) { Vero $s.Testo 'voce mancante'; [void]$L::T($s.Nome); [void]$L::T($s.Testo) }
            $t = Consiglio-Limite @((& $passo 60 100), (& $passo 62 104)) 1 $true 144; Vero $t 'consiglio mancante'; [void]$L::T($t)
            foreach ($t in (Core-Lenti $ibridoL).Frase, (Core-Lenti $x3dL).Frase) { Vero $t 'frase mancante'; [void]$L::T($t) }
            [void]$L::T('Memoria impegnata quasi al massimo: 58,1 GB su 61,3. Se finisce, il gioco può chiudersi: chiudi un programma pesante')
            foreach ($x in 'È acceso ISLC: svuota la memoria in cui Windows tiene pronti i file, che così vanno riletti dal disco. Se la RAM ti basta, prova a giocare senza.', 'In pausa fino alle 21:07', 'Messa in pausa fino alle 21:07', 'In gioco: X, 98 FPS', 'Controllo PC: un avviso', 'Controllo PC: 2 avvisi') { [void]$L::T($x) }
            Uguale $L::T('X: 30 minuti, 37,1 FPS veri, 73,5 con quelli generati. Cosa frenava: forse il processore. Controller scollegato alle 21:07. Tra 60 secondi riapro i programmi chiusi') "X: 30 minutes, 37.1 real FPS, 73.5 including generated ones. What held it back: maybe the processor. Controller disconnected at 21:07. I'll reopen the closed programs in 60 seconds"
            $resto = @($L::Mancanti.Keys | Where-Object { $_ -cnotmatch '^(X|ISLC|X \(X|nvcontainer|NVDisplay\.Container|a 1 GB|a 1|7+|intervalloSecondi|bilanciamento\.coreConcessi)$' }); Uguale ($resto -join ' | ') '' 'senza traduzione:'
        } finally { $L::Scegli('it') }
        Uguale $L::T('Scheda video') 'Scheda video' 'in italiano resta uguale:'
    }

    'File'
    Prova 'gli script sono UTF-8 con BOM, fine riga di Windows e senza errori di sintassi' {
        foreach ($f in Get-ChildItem "$qui\*.ps1") {
            $b = [IO.File]::ReadAllBytes($f.FullName); Vero ($b[0] -eq 0xEF -and $b[1] -eq 0xBB) "$($f.Name) senza BOM"; Vero ([IO.File]::ReadAllText($f.FullName) -notmatch '(?<!\r)\n') "$($f.Name): fine riga non di Windows"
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
    Prova 'ComfyUI «chiudi»: libera la memoria, chiede di uscire con le buone e non forza mai' {
        & {
            $s = Finto-Server @{ '/queue' = '{"queue_running":[],"queue_pending":[]}' }; $Cfg.comfyui.porta = $s.Porta; $Cfg.comfyui.azione = 'chiudi'; $Cfg.comfyui.percorso = (Get-Process -Id $PID).Path
            $script:chiesto = 0; $script:Fatto = @{}; $liberato = { @($s.Visto | Where-Object { $_ -like '/free*unload_models*' }).Count }
            try {
                # Senza una finestra non c'è niente da chiudere con le buone: resta aperto, con la memoria video liberata
                function Ha-Finestra { $false }; function Chiedi-Di-Uscire { $script:chiesto++; $false }
                $script:ComfyLiberato = $false; Svuota-ComfyUI; Svuota-ComfyUI; Uguale $script:chiesto 0 'senza finestra non si chiede:'; Uguale (& $liberato) 1 'memoria liberata una volta sola:'
                Uguale $script:Fatto.video.Testo 'Memoria video liberata da ComfyUI'; Vero ((Get-Content $FileLog -Encoding UTF8) -like '*Non ha una finestra da chiudere con le buone: resta aperto') 'registro, senza finestra'
                # Con una finestra gli si chiede di uscire, una volta sola; se non esce resta aperto
                function Ha-Finestra { $true }; $script:ComfyLiberato = $false; Svuota-ComfyUI; Svuota-ComfyUI; Uguale $script:chiesto 1 'chiesto una volta sola:'; Uguale (& $liberato) 2 'prima la memoria:'
                Vero ((Get-Content $FileLog -Encoding UTF8) -like '*Non si è chiuso*resta aperto') 'registro, non chiuso'
                # Se esce, lo dice
                function Chiedi-Di-Uscire { $true }; $script:ComfyLiberato = $false; $script:Fatto = @{}; Svuota-ComfyUI; Uguale $script:Fatto.video.Testo 'ComfyUI chiuso'
            } finally { $s.Ascolto.Stop(); $Cfg.comfyui.azione = 'libera'; $Cfg.comfyui.percorso = '' }
        }
    }
    Prova 'il motore non chiude mai niente a forza' {
        $forza = @(foreach ($f in 'motore.ps1', 'controllo.ps1', 'ciclo.ps1') { Select-String -Path "$qui\$f" -Pattern 'Stop-Process|taskkill|\.Kill\(|TerminateProcess' | ForEach-Object { $_.Line.Trim() } })
        # Le sole due eccezioni sono programmi avviati da PlayHush stesso: un comando esterno che non risponde più e PresentMon
        Uguale $forza.Count 2 ($forza -join ' | '); Vero ($forza[0] -like 'if (-not $p.WaitForExit($secondi ? 1000)) { try { $p.Kill() }*') $forza[0]; Vero ($forza[1] -like 'if (-not $g.Pm.WaitForExit(*)) { try { $g.Pm.Kill() }*') $forza[1]
    }

    'Processore'
    $gx = [pscustomobject]@{ Id = 10 }; $cb = @{ cpuTotaleMinima = 50; coreMinimi = 0.5; proteggi = @('mio*') }
    $a = Foto @(@(10, 1, 'gioco', 'C:\G\gioco.exe', 0), @(20, 1, 'zip', 'C:\z.exe', 0), @(30, 10, 'figlio', 'C:\x.exe', 0), @(40, 1, 'discord', 'C:\d.exe', 0), @(50, 1, 'aiuto', 'C:\G\bin\aiuto.exe', 0), @(60, 1, 'miotool', 'C:\m.exe', 0), @(70, 1, 'calmo', 'C:\c.exe', 0))
    $b = Foto @(@(10, 1, 'gioco', 'C:\G\gioco.exe', 40), @(20, 1, 'zip', 'C:\z.exe', 20), @(30, 10, 'figlio', 'C:\x.exe', 10), @(40, 1, 'discord', 'C:\d.exe', 10), @(50, 1, 'aiuto', 'C:\G\bin\aiuto.exe', 10), @(60, 1, 'miotool', 'C:\m.exe', 10), @(70, 1, 'calmo', 'C:\c.exe', 1))
    Prova 'frena solo chi disturba: non il gioco, la sua famiglia e i protetti' { Uguale (@(Scegli-Disturbatori $a $b 10 16 $gx $cb).Nome -join ',') 'zip' }
    $vf = { param([array]$righe) $h = @{}; foreach ($r in $righe) { $p = New-Object PlayHush.Processo; $p.Id = $r[0]; $p.Padre = $r[1]; $p.Nome = $r[2]; $p.Secondi = $r[3]; $p.Nascita = $r[0]; $h[[int]$r[0]] = $p.PSObject.BaseObject }; $h }
    Prova 'il registro occupato per un attimo non perde la riga' {
        Scrivi 'prima'; $chiuso = [IO.File]::Open($FileLog, 'Open', 'Read', 'None'); [PlayHush.ProvaRegistro]::Lascia($chiuso, 100)
        try { Uguale ([PlayHush.Registro]::Scrivi($FileLog, 'riga con registro occupato')) $true } finally { $chiuso.Dispose() }
        Uguale @((Get-Content $FileLog -Encoding UTF8) -like '*riga con registro occupato').Count 1
    }
    Prova 'registro bloccato a lungo: la riga si perde, ma niente si ferma' {
        $chiuso = [IO.File]::Open($FileLog, 'Open', 'Read', 'None')
        try { Scrivi 'riga che non entra'; Uguale ([PlayHush.Registro]::Scrivi($FileLog, 'riga che non entra')) $false } finally { $chiuso.Dispose() }
        Scrivi 'riga dopo il blocco'; $r = Get-Content $FileLog -Encoding UTF8; Uguale @($r -like '*riga che non entra').Count 0; Uguale @($r -like '*riga dopo il blocco').Count 1
    }
    Prova 'motore e finestra scrivono insieme nel registro: nessuna riga persa o mescolata' {
        # Sei fili scrivono dal codice della finestra mentre il motore scrive le sue righe e un altro programma tiene il file aperto in lettura
        $FileLog = "$tmp\insieme.log"; Scrivi 'inizio'; $lettore = [IO.File]::Open($FileLog, 'Open', 'Read', 'ReadWrite'); $fili = [PlayHush.ProvaRegistro]::Parti($FileLog, 6, 40)
        try { foreach ($i in 1..40) { Scrivi "motore riga $i" } } finally { foreach ($t in $fili) { $t.Join() }; $lettore.Dispose() }
        Uguale ([PlayHush.ProvaRegistro]::Perse) 0 'righe perse:'; $b = [IO.File]::ReadAllBytes($FileLog); Vero ($b[0] -ne 0xEF) 'il registro ha il BOM'; Uguale "$($b[-2]),$($b[-1])" '13,10' 'fine riga:'
        $r = @([IO.File]::ReadAllLines($FileLog)); Uguale $r.Count 281
        Uguale @($r | Where-Object { $_ -notmatch '^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d (inizio|filo \d riga \d+ x{200}|motore riga \d+)$' }).Count 0 'righe mescolate:'
        Uguale @($r | Sort-Object -Unique).Count 281 'righe doppie:'
    }
    Prova 'la vedetta avvisa alla seconda lettura di fila, e non per il gioco e la sua famiglia' {
        # Gioco 10, figlio 11, launcher 1; «zip» pesa solo sommando i suoi due processi; a 6 secondi si calma
        $foto = { param($t, $zip) & $vf @(@(0, 0, '', (99 * $t)), @(1, 0, 'launcher', (2 * $t)), @(10, 1, 'gioco', (8 * $t)), @(11, 10, 'figlio', (2 * $t)), @(20, 5, 'zip', $zip), @(21, 5, 'ZIP', $zip), @(30, 5, 'poco', (0.1 * $t)), @($PID, 5, 'io', (3 * $t))) }
        $v = New-Object PlayHush.Vedetta 10, 16, 50, 0.5, 2
        Vero ($null -eq $v.Guarda((& $foto 100 5), 100)) 'prima fotografia'; Uguale $v.Sospetto $false; Vero ($null -eq $v.Guarda((& $foto 102 5.8), 102)) 'una lettura non basta'; Uguale $v.Sospetto $true 'si guarda più spesso:'
        $a = $v.Guarda((& $foto 104 6.6), 104); Uguale ($a.Nomi -join ',') 'zip'; Uguale $a.Gioco 10; Uguale $a.Prima[20].Secondi 5 'si conta dall''inizio:'; Uguale $a.Da 100
        Vero ($null -eq $v.Guarda((& $foto 106 7.4), 106)) 'non si ripete'; Uguale $v.Sospetto $false 'già segnalato:'; Vero ($null -eq $v.Guarda((& $foto 108 7.4), 108)) 'calmo'; Vero ($null -eq $v.Guarda((& $foto 110 8.2), 110)) 'si ricomincia a contare'
        Vero ($null -eq $v.Guarda((& $foto 112 9), 112)) 'non prima di 10 secondi'; Uguale ($v.Guarda((& $foto 114 9.8), 114).Nomi -join ',') 'zip' 'poi sì:'
        $v.Ignora('zip'); foreach ($t in 126, 128, 130) { Vero ($null -eq $v.Guarda((& $foto $t (9.8 + ($t - 114) * 0.4)), $t)) 'ignorato' }; $v.Riguarda('zip'); foreach ($t in 132, 134) { $a = $v.Guarda((& $foto $t (9.8 + ($t - 114) * 0.4)), $t) }; Uguale ($a.Nomi -join ',') 'zip' 'riguardato:'
        $v = New-Object PlayHush.Vedetta 10, 64, 50, 0.5, 2; foreach ($t in 100, 102, 104, 106) { Vero ($null -eq $v.Guarda((& $foto $t (5 + $t)), $t)) 'processore scarico' }
    }
    Prova 'la vedetta conta anche chi è appena nato' {
        $v = New-Object PlayHush.Vedetta 10, 3, 50, 0.5, 2; [void]$v.Guarda((& $vf @(, @(10, 1, 'gioco', 5))), 0)
        [void]$v.Guarda((& $vf @(@(10, 1, 'gioco', 7), @(40, 5, 'nuovo', 1.5))), 2); $a = $v.Guarda((& $vf @(@(10, 1, 'gioco', 9), @(40, 5, 'nuovo', 4))), 4)
        Uguale ($a.Nomi -join ',') 'nuovo'; Uguale $a.Prima[40].Secondi 0; Uguale $a.Prima[40].Nome 'nuovo'; Uguale $a.Prima[10].Secondi 5
    }
    Prova 'la vedetta legge gli stessi processi e gli stessi tempi di WMI' {
        $v = [PlayHush.Vedetta]::Foto(); $w = Foto-Processi; $comuni = @($w.Values | Where-Object { $_.Id -and $v[$_.Id] }); Vero ($comuni.Count -ge 0.9 * $w.Count) "$($comuni.Count) su $($w.Count)"
        $diversi = @($comuni | Where-Object { $x = $v[$_.Id]; $x.Nome -ne $_.Nome -or $x.Padre -ne $_.Padre }); Uguale (@($diversi | ForEach-Object { "$($_.Id) $($_.Nome)/$($v[$_.Id].Nome)" }) -join ', ') ''
        $s = $w[$PID].Secondi - $v[$PID].Secondi; Vero ($s -ge 0 -and $s -lt 10) "tempi: $s"
    }
    Prova 'con l''avviso della vedetta decide sempre il motore' {
        & {
            $script:mosse = @(); $script:sec = 20
            function Foto-Processi { Foto @(@(10, 1, 'gioco', 'D:\G\g.exe', 100), @(11, 1, 'aiuto', 'D:\G\a.exe', 30), @(20, 1, 'zip', 'C:\z.exe', $script:sec), @(30, 1, 'altro', 'C:\y.exe', 20), @(40, 1, 'explorer', 'C:\e.exe', 20)) }
            function Cambia-Priorita($id, $nome, $classe) { $script:mosse += "$nome $classe"; $true }; function Limita-Core { }; function Adotta-Core { }
            $g = Nuova-Partita ([pscustomobject]@{ Id = 10; Nome = 'gioco'; Percorso = 'D:\G\g.exe' }); $script:Fatto = @{}
            $av = [pscustomobject]@{ Gioco = 10; Secondi = 4; Nomi = @('zip', 'aiuto', 'explorer'); Prima = (Foto @(@(10, 1, 'gioco', '', 60), @(11, 1, 'aiuto', '', 10), @(20, 1, 'zip', '', 10), @(30, 1, 'altro', '', 10), @(40, 1, 'explorer', '', 10))) }
            $script:Vedetta = New-Object PSObject | Add-Member ScriptMethod Ignora { param($n) $script:mosse += "ignora $n" } -PassThru | Add-Member ScriptMethod Riguarda { param($n) $script:mosse += "riguarda $n" } -PassThru
            Bilancia $g $av; Uguale ($script:mosse -join ',') 'zip Idle,ignora zip,ignora explorer' 'non la cartella del gioco, i protetti e chi non è nell''avviso:'
            Vero ($null -eq $g.Foto) 'il giro normale tiene il suo conto'; Uguale $g.Conta.Count 0; Vero $script:Fatto.processore.Testo.Contains('zip') 'finestra'
            # Un avviso ormai superato: chi pesava ha smesso
            $g.Frenati = @{}; $script:mosse = @(); $script:sec = 10.1; Bilancia $g $av; Uguale @($script:mosse -like 'zip*').Count 0 'avviso superato:'
            # Chi si calma lo libera il giro normale, e la vedetta torna a guardarlo
            $g.Frenati = @{ zip = @{ Calma = 2; Ids = @() } }; $g.Foto = Foto-Processi; $g.FotoOra = (Get-Date).AddSeconds(-10); $script:mosse = @(); function Rimetti-Priorita { }; function Rimetti-Core { }; Bilancia $g; Uguale $script:mosse[-1] 'riguarda zip'
        }
        $script:Vedetta = $null; $script:Fatto = @{}
    }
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
        # Processori finti: 8 core veloci con due thread e 16 a basso consumo, in ordine normale e al contrario
        $nucleo = { param($da, $thread, $classe, $l3) [pscustomobject]@{ Maschera = [long](([math]::Pow(2, $thread) - 1) * [math]::Pow(2, $da)); Classe = $classe; L3 = $l3 } }
        $ibrido = @(0..7 | ForEach-Object { & $nucleo ($_ * 2) 2 1 36 }) + @(16..31 | ForEach-Object { & $nucleo $_ 1 0 36 })
        Uguale ('{0:X}' -f (Maschera-Topologia $ibrido 32 2)) 'C0000000' 'ibrido:'; Uguale ('{0:X}' -f (Maschera-Topologia $ibrido 32 4)) 'F0000000' 'ibrido, 4 core:'
        $rovescio = @(0..15 | ForEach-Object { & $nucleo $_ 1 0 36 }) + @(0..7 | ForEach-Object { & $nucleo (16 + $_ * 2) 2 1 36 })
        Uguale ('{0:X}' -f (Maschera-Topologia $rovescio 32 2)) 'C000' 'core a basso consumo per primi:'; Uguale ('{0:X}' -f (Maschera-Core 24 32 2)) 'C0000000' 'il metodo di sempre lì avrebbe scelto i core veloci:'
        Uguale ('{0:X}' -f (Maschera-Topologia ($rovescio | Sort-Object { Get-Random }) 32 2)) 'C000' 'l''ordine in cui arrivano non conta:'
        # X3D doppio: 8 core con 96 MB di cache e 8 con 32, anche al contrario
        $x3d = @(0..7 | ForEach-Object { & $nucleo ($_ * 2) 2 0 96 }) + @(8..15 | ForEach-Object { & $nucleo ($_ * 2) 2 0 32 })
        Uguale ('{0:X}' -f (Maschera-Topologia $x3d 32 2)) 'F0000000' 'X3D doppio:'
        $x3dRovescio = @(0..7 | ForEach-Object { & $nucleo ($_ * 2) 2 0 32 }) + @(8..15 | ForEach-Object { & $nucleo ($_ * 2) 2 0 96 })
        Uguale ('{0:X}' -f (Maschera-Topologia $x3dRovescio 32 2)) 'F000' 'X3D doppio con la cache grande in fondo:'
        # Lettura non chiara: decide il metodo di sempre
        $uguali = @(0..7 | ForEach-Object { & $nucleo ($_ * 2) 2 0 96 }); Vero ($null -eq (Maschera-Topologia $uguali 16 2)) 'core tutti uguali'
        Vero ($null -eq (Maschera-Topologia @() 16 2)) 'nessuna lettura'; Vero ($null -eq (Maschera-Topologia (@($ibrido) + (& $nucleo 32 1 2 36)) 33 2)) 'tre tipi di core'
        Vero ($null -eq (Maschera-Topologia (@(0..7 | ForEach-Object { & $nucleo ($_ * 2) 2 0 0 }) + @(8..15 | ForEach-Object { & $nucleo ($_ * 2) 2 0 32 })) 32 2)) 'cache non letta'
        Vero ($null -eq (Maschera-Topologia (@(0..7 | ForEach-Object { & $nucleo ($_ * 2) 2 1 36 }) + (& $nucleo 16 1 0 36)) 17 2)) 'meno core lenti di quelli da concedere'
        # Nessun limite: processore piccolo, troppi thread, troppi core chiesti
        Uguale (Maschera-Topologia (@(0..1 | ForEach-Object { & $nucleo ($_ * 2) 2 1 12 }) + @(4..6 | ForEach-Object { & $nucleo $_ 1 0 12 })) 7 2) 0 'cinque core:'
        Uguale (Maschera-Topologia (@(0..15 | ForEach-Object { & $nucleo ($_ * 2) 2 1 36 }) + @(32..62 | ForEach-Object { & $nucleo $_ 1 0 36 })) 64 2) 0 '64 thread:'; Uguale (Maschera-Topologia $ibrido 32 21) 0 'al gioco resterebbero 3 core:'
        # Il processore vero: se Windows risponde, i core coprono tutti i thread una volta sola
        $veri = [PlayHush.Processore]::Nuclei()
        if ($veri) { $somma = [long]0; foreach ($x in $veri) { Vero (-not ($somma -band $x.Maschera)) 'due core con lo stesso thread'; $somma = $somma -bor $x.Maschera }; if ([Environment]::ProcessorCount -le 63) { Uguale $somma ([long]([math]::Pow(2, [Environment]::ProcessorCount) - 1)) 'thread coperti:' } }
        $script:Nuclei = $null; Vero ((Leggi-Nuclei) -is [array] -or $null -ne (Leggi-Nuclei)) 'lettura ripetibile'; $script:Nuclei = $null
        Uguale ('{0:X}' -f (Maschera-Core 24 32 2)) 'C0000000' 'core di due tipi'; Uguale (Maschera-Core 4 8 2) 0; Uguale (Maschera-Core 6 12 3) 0; Uguale (Maschera-Core 32 64 2) 0
    }
    Prova 'il limite di core si applica, passa ai figli e si toglie da tutti' {
        & {
            $un = [long]1; function Maschera-Limite { $un }   # vale anche sui server di GitHub, che hanno pochi core
            $bat = "$tmp\padrec.vbs"; Copy-Item "$env:WINDIR\System32\wscript.exe" "$tmp\padrec$PID.exe"; Copy-Item "$env:WINDIR\System32\ping.exe" "$tmp\figlioc$PID.exe"
            Set-Content $bat "WScript.Sleep 2500: CreateObject(`"WScript.Shell`").Run `"$tmp\figlioc$PID.exe -n 60 127.0.0.1`", 0, False: WScript.Sleep 60000"
            $p = Start-Process "$tmp\padrec$PID.exe" "`"$bat`"" -PassThru -WindowStyle Hidden; $tutti = Maschera-Piena ([Environment]::ProcessorCount)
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

    'Ricordo su disco'
    Prova 'il ricordo si sostituisce per intero e tiene una riserva' {
        Remove-Item "$FileStato*" -ErrorAction SilentlyContinue; $script:StatoBuono = $null
        Salva-Stato @{ programmi = @('C:\a.exe') }; Uguale (Test-Path "$FileStato.prima") $false 'riserva al primo salvataggio:'
        Salva-Stato @{ programmi = @('C:\a.exe', 'C:\b.exe'); piano = 'p1' }; Uguale (Test-Path "$FileStato.nuovo") $false 'file provvisorio rimasto:'
        $s = Leggi-Stato; Uguale ($s.programmi -join ',') 'C:\a.exe,C:\b.exe'; Uguale $s.piano 'p1'
        Uguale ((Get-Content "$FileStato.prima" -Raw | ConvertFrom-Json).programmi -join ',') 'C:\a.exe' 'riserva:'; Uguale ([IO.File]::ReadAllBytes($FileStato)[0]) 123 'senza BOM:'
    }
    Prova 'ricordo che non si può scrivere: dà errore e il file di prima resta intero' {
        Salva-Stato @{ programmi = @('C:\a.exe') }; $fermo = [IO.File]::Open($FileStato, 'Open', 'Read', 'Read')
        try { Errore { Salva-Stato @{ programmi = @() } } 'in-gioco.flag non si può scrivere' } finally { $fermo.Dispose() }
        Uguale ((Leggi-Stato).programmi -join ',') 'C:\a.exe'; Uguale (Test-Path "$FileStato.nuovo") $false 'file provvisorio rimasto:'
    }
    Prova 'ricordo rovinato: si mette da parte e si riparte dalla memoria o dalla riserva, mai da zero se si può evitare' {
        $rotto = '{"programmi":["C:\\a'; $avvisi = { @((Get-Content $FileLog -Encoding UTF8) -like '*AVVISO: Non riesco a leggere il ricordo*').Count }; $prima = & $avvisi
        # 1. Il motore ha in memoria l'ultimo ricordo buono
        Salva-Stato @{ programmi = @('C:\a.exe') }; Salva-Stato @{ programmi = @('C:\a.exe', 'C:\b.exe') }; [IO.File]::WriteAllText($FileStato, $rotto)
        Uguale ((Leggi-Stato).programmi -join ',') 'C:\a.exe,C:\b.exe' 'dalla memoria:'; Uguale ([IO.File]::ReadAllText("$FileStato.illeggibile")) $rotto 'copia al sicuro:'
        Uguale @((Get-Content $FileStato -Raw | ConvertFrom-Json).programmi).Count 2 'il file torna leggibile:'
        # 2. Dopo un riavvio la memoria non c'è più: vale la riserva. Qui il file è pieno di zeri, come dopo uno spegnimento a metà scrittura
        $script:StatoBuono = $null; [IO.File]::WriteAllText("$FileStato.prima", '{"programmi":["C:\\a.exe"],"piano":"p9"}'); [IO.File]::WriteAllBytes($FileStato, (New-Object byte[] 64))
        $s = Leggi-Stato; Uguale ($s.programmi -join ',') 'C:\a.exe' 'dalla riserva:'; Uguale $s.piano 'p9'; Uguale ([IO.File]::ReadAllBytes("$FileStato.illeggibile").Length) 64 'copia al sicuro:'
        Uguale (& $avvisi) $prima 'fin qui nessun avviso:'
        # 3. Niente memoria e niente riserva: il file resta da parte e chi usa il programma viene avvisato
        Remove-Item "$FileStato.prima"; $script:StatoBuono = $null; [IO.File]::WriteAllText($FileStato, $rotto)
        $s = Leggi-Stato; Uguale @($s.programmi).Count 0; Uguale ([IO.File]::ReadAllText("$FileStato.illeggibile")) $rotto 'copia al sicuro:'; Uguale (& $avvisi) ($prima + 1) 'avviso:'
        Remove-Item "$FileStato*"; $script:StatoBuono = $null
    }
    Prova 'se il ricordo non si può scrivere, non interviene' {
        & {
            $passi = 'Bilancia', 'Svuota-Ollama', 'Svuota-ComfyUI', 'Ferma-Contenitori', 'Rallenta-Fissi', 'Frena-Sfondo', 'Cambia-Piano', 'Controlla-Potenza', 'Chiudi-Programmi', 'Alleggerisci-Ram', 'Controlla-Disco'
            # Definiti qui dentro, valgono solo per questa prova
            . ([scriptblock]::Create(($passi | ForEach-Object { "function $_ { `$script:toccato += '$_' }" }) -join "`n")); function Pubblica { }
            Remove-Item "$FileStato*" -ErrorAction SilentlyContinue; $g = Nuova-Partita ([pscustomobject]@{ Id = 10; Nome = 'gioco'; Percorso = 'D:\G\g.exe' }); $g.Modo = 'attiva'
            function Salva-Stato { throw 'disco pieno' }; $script:toccato = @(); Entra-In-Gioco $g 'prova'
            Uguale ($script:toccato -join ',') '' 'passi fatti senza ricordo:'; Vero ((Get-Content $FileLog -Encoding UTF8) -like '*per ora non intervengo (disco pieno)') 'manca la riga nel registro'
            # Controprova: quando il ricordo si scrive, i passi partono tutti
            function Salva-Stato { }; $script:toccato = @(); Entra-In-Gioco $g 'prova'; Uguale $script:toccato.Count $passi.Count 'passi con il ricordo:'
        }
    }

    'RAM e maschere'
    Prova 'la RAM non si alleggerisce mai al gioco, alla sua famiglia e ai protetti' {
        $cartelle = $script:Cartelle
        try {
            $script:Cartelle = @('E:\GiochiProva\*'); $Cfg.alleggerisciRam = @('javaw', 'avvia', 'nipote', 'aiuto', 'chrome', 'discord', 'powershell', 'altrogioco'); $Cfg.alleggerisciComandi = @('*server.py*')
            # Il gioco è javaw (10), avviato da «avvia» (5); 11 e 12 sono suoi figli, 13 sta nella sua cartella, 25 è un altro programma in una cartella di giochi
            $foto = Foto @(@(5, 1, 'avvia', 'C:\L\avvia.exe', 0), @(10, 5, 'javaw', 'D:\Mine\javaw.exe', 0), @(11, 10, 'javaw', 'C:\altro\javaw.exe', 0), @(12, 11, 'nipote', 'C:\n.exe', 0), @(13, 1, 'aiuto', 'D:\Mine\aiuto.exe', 0),
                @(20, 1, 'javaw', 'C:\Java\javaw.exe', 0), @(21, 1, 'chrome', 'C:\c\chrome.exe', 0), @(22, 1, 'discord', 'C:\d\discord.exe', 0), @(23, 1, 'python', 'C:\py\python.exe', 0), @(24, 1, 'altro', 'C:\a.exe', 0),
                @(25, 1, 'altrogioco', 'E:\GiochiProva\x\altrogioco.exe', 0), @($PID, 1, 'powershell', 'C:\p.exe', 0))
            $r = @(Da-Alleggerire $foto ([pscustomobject]@{ Id = 10 }) @{ 10 = 'javaw server.py'; 23 = 'python server.py'; 24 = 'altro x' })
            Uguale (@($r | Where-Object { -not $_.Salta } | ForEach-Object Id | Sort-Object) -join ',') '20,21,23' 'da alleggerire:'
            Uguale (@($r | Where-Object Salta | ForEach-Object Id | Sort-Object) -join ',') '5,10,11,12,13,22,25' 'da non toccare:'
            # Senza una partita in corso restano fuori solo i protetti e le cartelle di giochi
            Uguale (@(Da-Alleggerire $foto $null @{} | Where-Object { -not $_.Salta } | ForEach-Object Id | Sort-Object) -join ',') '5,10,11,12,13,20,21'
        } finally { $script:Cartelle = $cartelle; $Cfg.alleggerisciRam = @(); $Cfg.alleggerisciComandi = @() }
    }
    Prova 'il gioco non viene aperto nemmeno se il suo nome è tra i programmi da alleggerire' {
        $n = "giocoram$PID"; $m = "altroram$PID"; [void](New-Item -ItemType Directory "$tmp\ramg", "$tmp\rama"); Copy-Item "$env:WINDIR\System32\ping.exe" "$tmp\ramg\$n.exe"; Copy-Item "$env:WINDIR\System32\ping.exe" "$tmp\rama\$m.exe"
        $gioco = Start-Process "$tmp\ramg\$n.exe" '-n 60 127.0.0.1' -WindowStyle Hidden -PassThru; $altro = Start-Process "$tmp\rama\$m.exe" '-n 60 127.0.0.1' -WindowStyle Hidden -PassThru
        try {
            $Cfg.alleggerisciRam = @($n, $m); $g = [pscustomobject]@{ Id = $gioco.Id }; $scelti = @(Da-Alleggerire (Foto-Processi) $g)
            Uguale (@($scelti | Where-Object Salta | ForEach-Object Id) -join ',') "$($gioco.Id)" 'da non toccare:'; Uguale (@($scelti | Where-Object { -not $_.Salta } | ForEach-Object Id) -join ',') "$($altro.Id)" 'da alleggerire:'
            Alleggerisci-Ram $g; $r = Get-Content $FileLog -Encoding UTF8
            Vero ($r -like "*RAM: non tocco $n, perché è il gioco*") 'manca la riga sul gioco'; Vero ($r -like '*RAM libera: da * (alleggeriti 1 programmi, nessuno chiuso)') 'il programma che non è il gioco andava alleggerito, e solo lui'
        } finally { Stop-Process -Id $gioco.Id, $altro.Id -ErrorAction SilentlyContinue; $Cfg.alleggerisciRam = @() }
    }
    Prova 'maschere dei core esatte anche tra 54 e 63 thread' {
        Uguale (Maschera-Piena 1) 1; Uguale (Maschera-Piena 16) 65535; Uguale ('{0:X}' -f (Maschera-Piena 56)) 'FFFFFFFFFFFFFF'; Uguale ('{0:X}' -f (Maschera-Piena 63)) '7FFFFFFFFFFFFFFF'; Uguale (Maschera-Piena 64) -1
        foreach ($t in 1..63) { $m = Maschera-Piena $t; Uguale ([Convert]::ToString($m, 2)) ('1' * $t) "$t thread:" }
        # Il conto di prima, con le potenze in virgola mobile: a 56 thread dava un bit solo, quindi nessun programma risultava «con tutti i core» e nessuno veniva limitato
        Vero ([long]([math]::Pow(2, 56) - 1) -ne (Maschera-Piena 56)) 'il vecchio conto a 56 thread tornava giusto'
        Uguale ('{0:X}' -f (Maschera-Core 8 16 2)) 'F000'; Uguale ('{0:X}' -f (Maschera-Core 28 56 2)) 'F0000000000000'; Uguale ('{0:X}' -f (Maschera-Core 30 60 3)) 'FC0000000000000'; Uguale ('{0:X}' -f (Maschera-Core 63 63 2)) '6000000000000000'
        # Fino a 52 thread il conto nuovo e quello vecchio coincidono; gli ultimi core stanno sempre dentro la maschera piena
        foreach ($t in 12, 16, 24, 32, 48, 52) { Uguale (Maschera-Core ($t / 2) $t 2) ([long](([math]::Pow(2, 4) - 1) * [math]::Pow(2, $t - 4))) "$t thread:" }
        foreach ($t in 54, 56, 60, 62) { $m = Maschera-Core ($t / 2) $t 2; Uguale ($m -band (Maschera-Piena $t)) $m "$t thread:"; Uguale ([Convert]::ToString($m, 2)) ('1111' + '0' * ($t - 4)) "$t thread:" }
        Uguale (Maschera-Core 32 64 2) 0 'oltre 63 thread resta spento:'
    }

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
    Prova 'chi si nasconde esce, chi ha una domanda aperta resta' {
        $forma = 'using System;using System.Windows.Forms;class P{[STAThread]static void Main(){var f=new Form{Text="Prova",Width=200,Height=90,StartPosition=FormStartPosition.Manual,Left=5,Top=5};f.FormClosing+=(s,e)=>{if(e.CloseReason==CloseReason.UserClosing){e.Cancel=true;AZIONE}};Application.Run(f);}}'
        try {
            foreach ($x in @("nascosto$PID", 'f.Hide();', $false), @("domanda$PID", '', $true)) {
                Add-Type -TypeDefinition $forma.Replace('AZIONE', $x[1]) -ReferencedAssemblies System.Windows.Forms -OutputAssembly "$tmp\$($x[0]).exe" -OutputType WindowsApplication
                $p = Start-Process "$tmp\$($x[0]).exe" -PassThru; Aspetta { [PlayHush.Chiusura]::Finestre($p.Id) -eq 2 } 8 'finestra'
                $Cfg.chiudiProgrammi = @($x[0]); Chiudi-Programmi; Uguale ([bool](Get-Process -Id $p.Id -ErrorAction SilentlyContinue)) $x[2] $x[0]; Uguale @((Leggi-Stato).programmi).Count ([int](-not $x[2])) 'da riaprire'
                Salva-Stato @{ programmi = @() }
            }
        } finally { $Cfg.chiudiProgrammi = @(); Get-Process "nascosto$PID", "domanda$PID" -ErrorAction SilentlyContinue | Stop-Process -Force; Remove-Item $FileStato -ErrorAction SilentlyContinue }
    }
    Prova 'le finestre nere di chi si chiude si nascondono, le altre no' {
        $cs = 'using System;using System.Diagnostics;using System.Windows.Forms;class P{[STAThread]static void Main(){var f=new Form{Text="Prova",Width=200,Height=90,StartPosition=FormStartPosition.Manual,Left=5,Top=5};f.FormClosed+=(s,e)=>{Process.Start(new ProcessStartInfo("conhost.exe","cmd.exe /c ping -n 5 127.0.0.1"){UseShellExecute=false});};Application.Run(f);}}'
        Add-Type -TypeDefinition $cs -ReferencedAssemblies System.Windows.Forms, System -OutputAssembly "$tmp\nera$PID.exe" -OutputType WindowsApplication
        $altra = Start-Process conhost.exe 'cmd.exe /c ping -n 9 127.0.0.1' -WindowStyle Minimized -PassThru
        try {
            $p = Start-Process "$tmp\nera$PID.exe" -PassThru; Aspetta { [PlayHush.Chiusura]::Finestre($p.Id) -eq 2 } 8 'finestra'
            $Cfg.chiudiProgrammi = @("nera$PID"); Chiudi-Programmi; Aspetta { $script:viste = @([PlayHush.Chiusura]::Nascoste() | Where-Object { $_[0] -ne '?' }); $script:viste } 5 'finestra nera nascosta'; Uguale $script:viste.Count 1; Vero (-not $altra.HasExited) 'toccata un''altra finestra'
        } finally { $Cfg.chiudiProgrammi = @(); Stop-Process -Id $altra.Id -Force -ErrorAction SilentlyContinue; Remove-Item $FileStato -ErrorAction SilentlyContinue }
    }
    Prova 'gli altri programmi: solo con finestra, mai gioco, protetti e strumenti' {
        & {
            $io = [Diagnostics.Process]::GetCurrentProcess().SessionId; $foto = @{}
            foreach ($r in @(1, 0, 'mioavvio', 'C:\A\a.exe'), @(2, 1, 'gioco', 'C:\G\g.exe'), @(3, 0, 'nuovo', 'C:\N\n.exe'), @(4, 0, 'spotify', 'C:\S\s.exe'), @(5, 0, 'wemod', 'C:\W\w.exe'), @(6, 0, 'aiuto', 'C:\G\aiuto.exe'), @(7, 0, 'setup-x', 'C:\X\x.exe'), @(8, 0, 'lasciami', 'C:\L\l.exe'), @(9, 0, 'steamwebhelper', 'C:\St\w.exe')) { $foto[$r[0]] = [pscustomobject]@{ Id = $r[0]; Padre = $r[1]; Sessione = $io; Nome = $r[2]; Percorso = $r[3]; Secondi = 0 } }
            $Cfg.bilanciamento.proteggi = @('lasciami')
            function Con-Finestra($id) { $true }
            Uguale (@(Altri-Programmi ([pscustomobject]@{ Id = 2 }) $foto) -join ',') 'nuovo'; $Cfg.bilanciamento.proteggi = @()
        }
    }
    Prova 'Claude al lavoro non si chiude' {
        $casa = $env:USERPROFILE; $env:USERPROFILE = "$tmp\casa"; [void](New-Item -ItemType Directory -Force "$tmp\casa\.claude\sessions"); $f = "$tmp\casa\.claude\sessions\1.json"
        try {
            function Get-Process { [pscustomobject]@{ ProcessName = 'claude' } }
            $ora = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
            Set-Content $f "{`"pid`":1,`"status`":`"busy`",`"statusUpdatedAt`":1}"; Vero (Al-Lavoro 'claude') 'occupato'
            Set-Content $f "{`"pid`":1,`"status`":`"idle`",`"statusUpdatedAt`":$ora}"; Vero (Al-Lavoro 'claude') 'appena finito'
            Set-Content $f "{`"pid`":1,`"status`":`"idle`",`"statusUpdatedAt`":$($ora - 15000)}"; Vero (Al-Lavoro 'claude') 'fermo da poco'
            Set-Content $f "{`"pid`":1,`"status`":`"idle`",`"statusUpdatedAt`":$($ora - 40000)}"; Uguale (Al-Lavoro 'claude') '' 'fermo'
            Uguale (Al-Lavoro 'altro' 0.9) 'sta lavorando'; Uguale (Al-Lavoro 'altro' 0.1) ''
        } finally { $env:USERPROFILE = $casa }
    }
    Prova 'il controllo del PC legge e non dà errori' { $r = @(Controlli-PC); Vero ($r.Count -ge 4) "solo $($r.Count) voci"; Uguale @($r | Where-Object { $_.Esito -notin 'ok', 'attenzione', 'info' -or -not $_.Testo }).Count 0 }

    Prova 'stabilità: conta i problemi già annotati da Windows' {
        $ora = Get-Date '2026-01-09 21:07:10'; $x = { param($t, $m = 0) [pscustomobject]@{ Tipo = $t; Ora = $ora.AddMinutes(-$m) } }
        $r = @(Voci-Stabilita @()); Uguale $r.Count 1; Uguale $r[0].Esito 'ok'
        $r = @(Voci-Stabilita @((& $x 'video'), (& $x 'video'), (& $x 'video' 60))); Uguale $r.Count 1; Uguale $r[0].Esito 'attenzione'; Vero ($r[0].Testo -like "Negli ultimi 7 giorni: 2 volte, l'ultima il 09/01 alle 21:07.*") $r[0].Testo
        Uguale (Voci-Stabilita @(& $x 'spento')).Esito 'info' 'uno solo:'; Uguale (Voci-Stabilita @((& $x 'spento'), (& $x 'spento' 9))).Esito 'attenzione'; Uguale (Voci-Stabilita @(& $x 'corretto')).Esito 'info'; Uguale (Voci-Stabilita @(& $x 'blu')).Esito 'attenzione'
        Uguale (@(Pulitori-Accesi @('explorer', 'Intelligent standby list cleaner ISLC', 'memreduct')) | Sort-Object) @('ISLC', 'Mem Reduct'); Uguale @(Pulitori-Accesi @('explorer', 'steam')).Count 0
    }
    Prova 'stabilità: la lettura vera funziona ed è breve' { $t = Measure-Command { $script:letti = @(Eventi-Stabilita (Get-Date).AddDays(-7)) }; Vero ($t.TotalSeconds -lt 3) "$($t.TotalSeconds) secondi"; Uguale @($script:letti | Where-Object { $_.Tipo -notin 'video', 'hardware', 'corretto', 'blu', 'spento', 'memoria' -or $_.Ora -isnot [datetime] }).Count 0; $null = Riavvio-InSospeso }
    Prova 'memoria impegnata: avvisa solo quando lo spazio manca davvero' {
        Uguale @(Voce-Impegno (& $impegno 89 24) $true).Count 0 'normale:'; Uguale (Voce-Impegno (& $impegno 95 24) $true).Esito 'info'
        Uguale (Voce-Impegno (& $impegno 40 0) $false).Esito 'info' 'paging spento e basta:'; Uguale (Voce-Impegno (& $impegno 40 0) $true).Esito 'attenzione'; Uguale (Voce-Impegno (& $impegno 95 0) $false).Esito 'attenzione'
        $m = Stato-Memoria; Vero ($m.MassimoGB -gt 0 -and $m.ImpegnataGB -gt 0 -and $m.ImpegnataGB -le $m.MassimoGB -and $m.Impegno -ge 0 -and $m.Impegno -le 100 -and $m.Libera -gt 0) "$m"
        $x = "<Event><UserData><M xmlns='x'><ProcessInfo>$(foreach ($p in @('b.exe', 2), @('a.exe', 1), @('a.exe', 2), @('', 0)) { "<P><Name>$($p[0])</Name><CommitCharge>$($p[1] * 1GB)</CommitCharge></P>" })</ProcessInfo></M></UserData></Event>"
        Uguale (Chi-Occupava $x) 'a 3 GB, b 2 GB'; Uguale (Chi-Occupava '<Event><System/></Event>') ''
        $o = Get-Date; $r = @(Voci-Stabilita @([pscustomobject]@{ Tipo = 'memoria'; Ora = $o; Chi = 'a 3 GB' }, [pscustomobject]@{ Tipo = 'memoria'; Ora = $o.AddHours(-1); Chi = '' })); Uguale $r[0].Esito 'attenzione'; Vero ($r[0].Testo -like '*2 volte*Ne tenevano di più: a 3 GB.') $r[0].Testo
    }
    Prova 'in partita la memoria impegnata si dice una volta sola, e non per un picco' {
        $g = Nuova-Partita ([pscustomobject]@{ Id = -5; Nome = 'x'; Percorso = '' }); $g.Modo = 'attiva'; $script:Fatto = @{}
        foreach ($n in 97, 80, 96) { Controlla-Impegno $g (& $impegno $n 24) }; Uguale $script:Fatto.Count 0 'un picco solo:'
        Controlla-Impegno $g (& $impegno 95 24); Uguale $script:Fatto.ram.Esito 'attenzione'; $script:Fatto = @{}; Controlla-Impegno $g (& $impegno 99 24); Uguale $script:Fatto.Count 0; Uguale (Massimo $g.Impegno) 99
        Uguale @(@(Righe-Partita ([pscustomobject]@{ MemoriaImpegnataMassima = '89' })) -like 'Memoria impegnata*').Count 0; Uguale @(@(Righe-Partita ([pscustomobject]@{ MemoriaImpegnataMassima = '96' })) -like 'Memoria impegnata*96%*').Count 1
    }
    Prova 'HAGS: ne parla solo se cambia qualcosa' {
        Uguale ([PlayHush.Hags]::Stato(3)) 1; Uguale ([PlayHush.Hags]::Stato(1)) 0; Uguale ([PlayHush.Hags]::Stato(2)) -1 'non supportata:'; Uguale ([PlayHush.Hags]::Leggi('scheda che non esiste')) -1
        $quante = { param($s, $n, $gb, $p) @(Voce-Hags $s $n $gb $p).Count }
        Uguale (& $quante 1 'NVIDIA GeForce RTX 4070 SUPER' 12 $vramPiena) 0; Uguale (& $quante 1 'NVIDIA GeForce RTX 4060' 8 @()) 0 'memoria mai piena:'; Uguale (& $quante 0 'NVIDIA GeForce RTX 3080' 10 $vramPiena) 0; Uguale (& $quante -1 'NVIDIA GeForce RTX 4060' 8 $vramPiena) 0
        Vero ((Voce-Hags 0 'NVIDIA GeForce RTX 5070 Laptop GPU' 8 @()).Testo -like 'È spenta.*'); Vero ((Voce-Hags 1 'NVIDIA GeForce RTX 4060' 8 $vramPiena).Testo -like '*Frame Generation non funziona.') 'RTX 4060'; Vero ((Voce-Hags 1 'NVIDIA GeForce RTX 3070' 8 $vramPiena).Testo -notlike '*Frame Generation*') 'RTX 3070'
    }
    Prova 'overlay: un sospetto prudente, una volta per gioco e solo senza altre cause' {
        $rg = { param($s, $fr = 'scheda video', $ram = '', $imp = 50) [pscustomobject]@{ Gioco = 'A'; ScattiAlMinuto = $s; Freno = $fr; RamPiena = $ram; MemoriaImpegnataMassima = $imp; Overlay = '' } }; $nomi = 'explorer', 'RTSS', 'Discord'
        Uguale (Sospetto-Overlay (& $rg 12) @() $nomi) 'Discord, RivaTuner'; Uguale (Sospetto-Overlay (& $rg 12) @() @('explorer')) '' 'nessun overlay:'
        foreach ($r in (& $rg 4), (& $rg 12 'processore'), (& $rg 12 'memoria video'), (& $rg 12 ''), (& $rg 12 'misto' 'x 9 GB'), (& $rg 12 'misto' '' 93)) { Uguale (Sospetto-Overlay $r @() $nomi) '' "$r" }
        Uguale (Sospetto-Overlay (& $rg 12) @([pscustomobject]@{ Gioco = 'A'; Overlay = 'Discord' }) $nomi) '' 'già detto:'; Vero (Sospetto-Overlay (& $rg 12) @([pscustomobject]@{ Gioco = 'B'; Overlay = 'Discord' }) $nomi) 'un altro gioco'
    }
    Prova 'la pausa a tempo finisce da sola, quella normale no' {
        & {
            $albero = [Management.Automation.Language.Parser]::ParseFile("$qui\ciclo.ps1", [ref]$null, [ref]$null)
            foreach ($f in $albero.FindAll({ param($a) $a -is [Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -in 'Metti-Pausa', 'Un-Giro' }, $true)) { . ([scriptblock]::Create($f.Extent.Text)) }
            function Scrivi($t) { $script:detto = $t }; function Pubblica { }; function Controlla-Scritture { }; function Sta-Partendo { }; function Uso-3D { @{} }; function Cerca-Gioco($u) { }
            $FileStato = "$tmp\nessuno.flag"; $script:gioco = $null; $script:sopra = 0; $script:chiusoAlle = $null; $script:contato = Get-Date
            Metti-Pausa $true 60; Un-Giro; Uguale $script:Pausa $true; Vero ($script:detto -like 'Messa in pausa fino alle *') $script:detto
            $script:pausaFino = (Get-Date).AddSeconds(-1); Un-Giro; Uguale $script:Pausa $false; Uguale $script:detto 'Pausa finita'
            Metti-Pausa $true; Uguale $script:pausaFino $null; Un-Giro; Uguale $script:Pausa $true; Metti-Pausa $false
        }
    }
    # Le funzioni di ciclo.ps1 che servono a una prova, prese dal file senza farlo partire
    $delCiclo = { param([string[]]$nomi) $albero = [Management.Automation.Language.Parser]::ParseFile("$qui\ciclo.ps1", [ref]$null, [ref]$null)
        $f = @($albero.FindAll({ param($a) $a -is [Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -in $nomi }, $true)); if ($f.Count -ne $nomi.Count) { throw "in ciclo.ps1 mancano: $($nomi -join ', ')" }
        [scriptblock]::Create(($f | ForEach-Object { $_.Extent.Text }) -join "`n") }
    Prova 'scelta di un programma: un ordine solo cambia i due elenchi insieme, e le scelte veloci non si perdono' {
        $salvo = $Cfg
        try {
            & {
                . (& $delCiclo 'Scegli-Programma', 'Libera-Protetti', 'Esegui-Ordine')
                function Carica-Config { $script:Cfg = Leggi-Config $FileConfig }; function Pubblica-Config { $script:pubblicate++ }
                $FileConfig = "$tmp\scelte.json"; $FileStato = "$tmp\nessuno.flag"; $script:pubblicate = 0
                Set-Content $FileConfig '{"lingua":"it","chiudiProgrammi":["vecchio"],"bilanciamento":{"proteggi":["mio"]}}'
                $ordine = { param($nome, $scelta) Esegui-Ordine ([pscustomobject]@{ Azione = 'programma'; Voce = $nome; Valore = $scelta }) }
                $elenchi = { $j = Get-Content $FileConfig -Raw -Encoding UTF8 | ConvertFrom-Json; "$($j.chiudiProgrammi -join ',') / $($j.bilanciamento.proteggi -join ',')" }
                # Tre scelte una dietro l'altra, come tre clic veloci: con i due ordini separati di prima l'ultima cancellava le altre
                & $ordine 'uno' 2; & $ordine 'due' 2; & $ordine 'tre' 1; Uguale (& $elenchi) 'vecchio,uno,due / mio,tre'
                # Da «chiudi» a «lascia stare»: esce da un elenco ed entra nell'altro nella stessa scrittura
                & $ordine 'UNO' 1; Uguale (& $elenchi) 'vecchio,due / mio,tre,UNO'
                & $ordine 'due' 0; & $ordine 'tre' 0; & $ordine 'uno' 0; Uguale (& $elenchi) 'vecchio / mio'; Uguale $script:pubblicate 7 'la finestra riceve ogni volta la configurazione nuova:'
                Uguale (Get-Content $FileConfig -Raw -Encoding UTF8 | ConvertFrom-Json).lingua 'it' 'il resto della configurazione:'
                Errore { Scegli-Programma 'x' 7 } 'scelta non valida'; Errore { Scegli-Programma '' 1 } 'scelta non valida'; Uguale (& $elenchi) 'vecchio / mio' 'dopo un ordine sbagliato:'
            }
        } finally { $script:Cfg = $salvo }
    }
    Prova 'Controllo PC in partita non parte, e la finestra ha sempre una risposta' {
        & {
            . (& $delCiclo 'Esegui-Controlli'); $script:volte = 0
            function Controlli-PC { $script:volte++; [pscustomobject]@{ Nome = 'x'; Esito = 'ok'; Testo = 't'; Apri = ''; Obiettivo = '' } }
            try {
                $script:gioco = [pscustomobject]@{ Id = 1 }; $r = @(Esegui-Controlli); Uguale $script:volte 0 'controlli fatti in partita:'; Uguale $r.Count 1
                Uguale $r[0].Testo 'In partita il controllo non parte, per non disturbare il gioco. Riprova a partita finita.'; Uguale $r[0].Esito 'info'
                $script:gioco = $null; $r = @(Esegui-Controlli); Uguale $script:volte 1 'fuori partita:'; Uguale $r[0].Nome 'x'
                function Controlli-PC { throw 'driver muto' }; $r = @(Esegui-Controlli); Uguale $r.Count 1; Uguale $r[0].Testo 'Il controllo non è riuscito: driver muto'
                Vero ((Get-Content $FileLog -Encoding UTF8) -like '*Controllo PC non riuscito: driver muto') 'manca la riga nel registro'
            } finally { $script:gioco = $null }
        }
    }
    Prova 'Controllo PC nella finestra: in partita il pulsante è spento e la pagina non fa partire niente' {
        $c = [IO.File]::ReadAllText("$qui\src\Finestra.cs")
        Vero ($c -match 'case "ordine:controlli": if \(inPartita\) break;') 'il pulsante parte anche in partita'
        Vero ($c -match 'nome == "ControlloPC" && !opz\.Demo\) \{ if \(string\.IsNullOrEmpty\(controlliVisti\) && !inPartita\)') 'entrando nella pagina il controllo parte anche in partita'
        Vero ($c -match 'if \(inPartita\) \{ v\["puoControllare"\] = false;') 'il pulsante non si spegne'
        Uguale ([regex]::Matches($c, 'ponte\.Invia\("controlli"\)').Count) 3 'punti che fanno partire il controllo (ognuno deve guardare inPartita):'
    }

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

    Prova 'dice se il disco è tornato da solo in pochi secondi' {
        & {
            $ora = Get-Date; $script:dopo = 1.4; function Collegamento-Usb($n) { 'USB\UNO' }; function Arrivo-Usb($id) { $ora.AddSeconds($script:dopo) }
            function Eventi-Scollegamento($dal) { [pscustomobject]@{ Ora = $ora; Dispositivo = 'USB\UNO' } }; function Eventi-Disco($dal) { if ($script:poi) { [pscustomobject]@{ Ora = $ora.AddMinutes(5); Numero = 1 } } }
            $d = [pscustomobject]@{ Lettera = 'X'; Numero = 1; Nome = 'Uno' }; $testo = { Testo-Disco @(Problemi-Dischi $d)[0] }
            Vero ((& $testo) -like '*tornato da solo dopo un secondo.*cambia prima il cavo*') (& $testo)
            foreach ($x in 300, -60) { $script:dopo = $x; Vero ((& $testo) -like '*Se non l''hai staccato tu*') "rientro $x" }   # tornato con calma, oppure arrivo non ancora aggiornato
            $script:dopo = 1; $script:poi = $true; Vero ((& $testo) -notlike '*tornato da solo*') 'l''ultimo problema è un errore, non uno scollegamento'; $script:poi = $false
        }
    }

    'Scritture NVIDIA'
    $scr = { param($minuti, [array]$righe) @{ Ora = ([datetime]'2026-01-01').AddMinutes($minuti); Righe = @($righe | ForEach-Object { [pscustomobject]@{ Chiave = $_[0]; Nome = $_[1]; Nato = [datetime]'2026-01-01'; GB = $_[2] } }) } }
    Prova 'il ritmo delle scritture si conta tra due letture e per programma' {
        $a = & $scr 0 @(@('1', 'NVDisplay.Container', 50), @('2', 'nvcontainer', 1)); $b = & $scr 30 @(@('1', 'NVDisplay.Container', 52), @('2', 'nvcontainer', 1), @('3', 'nvcontainer', 0.5))
        $r = @(Ritmo-Scritture $a $b); Uguale ($r | Where-Object Nome -eq 'NVDisplay.Container').GBOra 4; Uguale ($r | Where-Object Nome -eq 'nvcontainer').GBOra 1 'chi è appena nato conta da zero:'
        Uguale @(Ritmo-Scritture $a (& $scr 5 @(, @('1', 'x', 60)))).Count 0 'cinque minuti sono pochi:'
    }
    Prova 'distingue il difetto del driver da una registrazione, con qualsiasi versione' {
        $v = { param($n, $gb) Voce-Scritture @([pscustomobject]@{ Nome = 'nvcontainer'; GBOra = 0.002 }, [pscustomobject]@{ Nome = $n; GBOra = $gb }) '700.12' }
        $x = & $v 'NVDisplay.Container' 6.2; Uguale $x.Esito 'attenzione'; Vero ($x.Testo -like '*6*2 GB*700.12*') $x.Testo
        Uguale (& $v 'NVDisplay.Container' 0.07).Esito 'ok' 'decine di MB sono normali:'; Uguale (& $v 'nvcontainer' 8).Esito 'info'
    }
    Prova 'le scritture si leggono una volta all''ora e si avvisa una volta sola' {
        & {
            $script:ScrittureNv = $null; $script:ScrittureAvvisate = $false; $script:avvisi = 0; $script:letture = 0; $script:gb = 0; function Avvisa($t) { $script:avvisi++ }; function Driver-Nvidia { '700.12' }
            function Scritture-Nvidia { $script:letture++; @{ Ora = Get-Date; Righe = @([pscustomobject]@{ Chiave = '1'; Nome = 'NVDisplay.Container'; Nato = Get-Date; GB = $script:gb }) } }
            Controlla-Scritture; Controlla-Scritture; Uguale $script:letture 1; Uguale $script:avvisi 0
            foreach ($i in 1..3) { $script:ScrittureNv.Ora = (Get-Date).AddMinutes(-61); $script:gb += 7; Controlla-Scritture }; Uguale $script:letture 4; Uguale $script:avvisi 1
            $script:ScrittureNv = $null; $script:RitmoNv = $null; $script:ScrittureAvvisate = $false
        }
    }

    'Schermo e NVIDIA'
    $nvs = { param($v, $l, $vrr = 1) @{ $NvGsync = 1; $NvVrr = $vrr; $NvVSync = $v; $NvLimite = $l } }
    Prova 'avvisa di limiti di FPS e di G-Sync che non lavora' {
        $u = [pscustomobject]@{ Titolo = 'Corse'; Presentazione = 'Composed: Flip' }
        $r = @(Avvisi-Schermo 240 (& $nvs $VSyncNo 237) $true 120 $u); Uguale (@($r | Where-Object Esito -eq 'attenzione').Nome -join ',') 'G-Sync,Limite di FPS'; Vero ("$($r.Testo)" -like '*RivaTuner ferma i giochi a 120 FPS*') "$($r.Testo)"; Vero ($r.Nome -contains 'V-Sync con G-Sync') 'manca V-Sync'
        $r = @(Avvisi-Schermo 240 (& $nvs $VSyncNo 237) $true 0 $null); Uguale ($r.Nome -join ',') 'MPO,V-Sync con G-Sync'; Uguale @($r | Where-Object Esito -eq 'attenzione').Count 0
        $r = @(Avvisi-Schermo 144 (& $nvs $VSyncSi 138) $true 0 $u)[0]; Uguale $r.Apri '' 'con Flip:'; Vero ($r.Testo -like '*si aggiorna dopo la prossima.') $r.Testo
        $u.Presentazione = 'Composed: Copy with GPU GDI'; Vero (@(Avvisi-Schermo 144 (& $nvs $VSyncSi 138) $true 0 $u)[0].Apri -like 'ms-settings:*') 'con Copy serve il pulsante'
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
    Prova '«Applica» salva prima i valori, scrive solo il necessario e «Torna a prima» li rimette' {
        & {
            $script:gioco = $null; $script:finto = & $nvs $VSyncNo 0; $script:finto[$NvLatenza] = 1; $script:scritture = 0; $script:rifiuta = 0; $script:copiaPrima = $false
            function Leggi-Nvidia { $script:finto.Clone() }; function Hz-Schermo { 144 }
            function Scrivi-Nvidia($c, $x) { $script:copiaPrima = Test-Path $FileNvidia; if ($script:rifiuta) { return $script:rifiuta }; $script:scritture++; for ($i = 0; $i -lt @($c).Count; $i++) { if (@($x)[$i] -eq '') { $script:finto.Remove(@($c)[$i]) } else { $script:finto[@($c)[$i]] = [int]@($x)[$i] } }; 0 }
            $foto = { @($script:finto.Keys | Sort-Object | ForEach-Object { "$_=$($script:finto[$_])" }) -join ' ' }; $inizio = & $foto
            $firme = { param($o) (@(Consigli-Nvidia (Leggi-Nvidia) 144 | Where-Object { $_.Obiettivo -eq $o -and $_.Firma }).Firma) -join '|' }; $ritorno = { (@(Ritorno-Nvidia (Leggi-Nvidia)).Firma) -join '|' }
            Vero (@(Consigli-Nvidia (Leggi-Nvidia) 144 | Where-Object { $_.Nome -like '*DLSS*' -and $_.Firma }).Count -eq 0) 'il DLSS non si tocca'
            Errore { Cambia-Nvidia 'equilibrato' 'altro' } 'cambiate nel frattempo'; Uguale $script:scritture 0
            $script:rifiuta = -137; Errore { Cambia-Nvidia 'equilibrato' (& $firme 'equilibrato') } 'codice -137'; Uguale (Test-Path $FileNvidia) $false 'copia rimasta dopo un rifiuto'; $script:rifiuta = 0
            $t = Cambia-Nvidia 'equilibrato' (& $firme 'equilibrato'); Vero ($t -like 'Fatto: 3 voci cambiate*') $t; Vero $script:copiaPrima 'i valori di prima vanno salvati prima di scrivere'
            Uguale $script:finto[$NvVSync] $VSyncSi; Uguale $script:finto[$NvLimite] 138; Uguale $script:finto[$NvLatenza] 0; Uguale (& $firme 'equilibrato') ''
            # Un secondo obiettivo non fa dimenticare i valori di partenza, neanche di una voce che non c'era
            [void](Cambia-Nvidia 'qualita' (& $firme 'qualita')); Uguale $script:finto[$NvTexture] -10; Vero ((@(Prima-Nvidia).nome) -contains 'Filtro texture, qualità') 'texture non salvata'
            [void](Cambia-Nvidia 'fps' (& $firme 'fps')); $script:gioco = 'x'; Errore { Cambia-Nvidia 'indietro' (& $ritorno) } 'Chiudi prima il gioco'; $script:gioco = $null
            $t = Cambia-Nvidia 'indietro' (& $ritorno); Vero ($t -like 'Fatto:*come prima*') $t; Uguale (& $foto) $inizio 'non è tornato com''era'; Uguale (Test-Path $FileNvidia) $false; Uguale @(Ritorno-Nvidia (Leggi-Nvidia)).Count 0
        }
        $script:gioco = $null
    }
    Prova 'la lettura del driver non dà errori, con o senza scheda NVIDIA' { $n = Leggi-Nvidia; Vero ($null -eq $n -or $n -is [hashtable]) "$n" }

    'Fotogrammi e confronto'
    Prova 'chi era occupato si chiude appena si libera, gli altri aspettano il minuto' {
        & {
            $script:libero = $false; $script:chiesti = @(); $Cfg.chiudiProgrammi = @('claude', 'brave')
            function Al-Lavoro($n) { if ($n -eq 'claude' -and $script:libero) { '' } else { 'occupato' } }
            function Chiudi-Programmi($g, $solo) { $script:chiesti += $solo; $script:InAttesa = @() }
            $script:InAttesa = @('claude', 'brave', 'altro')
            Riprova-Chiusure $null; Uguale $script:chiesti.Count 0; $script:libero = $true; Riprova-Chiusure $null
            Uguale ($script:chiesti -join ',') 'claude'; Uguale ($script:InAttesa -join ',') 'brave,altro'
        }
        $script:InAttesa = @(); $Cfg.chiudiProgrammi = @()
    }
    Prova 'la misura fatta mentre si chiudono programmi si scarta' {
        $pmPrima = $script:PresentMon; $script:PresentMon = 'finto'
        try {
            & {
                function Pubblica { }; function Controlla-Presentazione { }
                $g = Nuova-Partita ([pscustomobject]@{ Id = -5; Nome = 'x'; Percorso = '' }); $g.Limiti = @(); $g.PmFile = "$tmp\scarta.csv"
                $campione = { Set-Content $g.PmFile (@('SwapChainAddress,MsBetweenPresents') + @(1..200 | ForEach-Object { '0x1,10' })); $g.Pm = [pscustomobject]@{ HasExited = $true; ExitCode = 0 } }
                $g.PmInizio = (Get-Date).AddSeconds(-30); $script:UltimaChiusura = (Get-Date).AddSeconds(-10); & $campione; Misura-Fotogrammi $g
                Uguale $g.Ms.Count 0 'da scartare'; Uguale (Test-Path $g.PmFile) $false 'file rimasto'; Vero ($g.PmProssimo -le (Get-Date)) 'non riprova subito'
                Misura-Fotogrammi $g; Vero ($null -eq $g.Pm) 'riparte prima di 20 secondi dalla chiusura'
                $script:UltimaChiusura = (Get-Date).AddSeconds(-60); & $campione; Misura-Fotogrammi $g; Uguale $g.Ms.Count 200 'da tenere'
            }
        } finally { $script:PresentMon = $pmPrima; $script:UltimaChiusura = [datetime]::MinValue }
    }
    Prova 'si accorge subito di un gioco che parte, e chiede il percorso una volta sola per nome' {
        $script:Visti = $null; $script:NonGioco = @{}; $script:chiesti = 0; $cartelle = $script:Cartelle; $script:Cartelle = @('C:\Giochi\*'); $vecchie = $Cfg.escludi
        $script:aperti = @([pscustomobject]@{ Id = 1; ProcessName = 'vecchio' })
        function Get-Process { $script:aperti }
        function Get-CimInstance($classe, $Filter, $Property, $ErrorAction) { $script:chiesti++; [pscustomobject]@{ ExecutablePath = $(if ($Filter -match '=(2|4|5)$') { 'C:\Giochi\Uno\g.exe' } else { 'C:\Altro\a.exe' }) } }
        try {
            Uguale (Sta-Partendo) $false 'primo giro'; Uguale $script:chiesti 0 'primo giro senza domande'
            $script:aperti += [pscustomobject]@{ Id = 2; ProcessName = 'gioco' }; Uguale (Sta-Partendo) $true 'gioco nuovo'; Uguale (Sta-Partendo) $false 'gioco già visto'
            $script:aperti += [pscustomobject]@{ Id = 3; ProcessName = 'altro' }; Uguale (Sta-Partendo) $false 'altro programma'; Uguale $script:chiesti 2 'domande'
            $script:aperti += [pscustomobject]@{ Id = 6; ProcessName = 'altro' }; Uguale (Sta-Partendo) $false 'altro programma, seconda volta'; Uguale $script:chiesti 2 'nome già noto'
            $script:aperti += [pscustomobject]@{ Id = 4; ProcessName = 'gioco' }; Uguale (Sta-Partendo) $true 'gioco riaperto'
            $Cfg.escludi = @('escluso'); $script:aperti += [pscustomobject]@{ Id = 5; ProcessName = 'escluso' }; Uguale (Sta-Partendo) $false 'programma escluso'
        } finally { $Cfg.escludi = $vecchie; $script:Cartelle = $cartelle; $script:Visti = $null; $script:NonGioco = @{} }
    }
    Prova 'dopo Docker la macchina virtuale di WSL si spegne subito, solo se non la usa nessuno' {
        $script:fatti = @(); $script:elenchi = @(); $script:esito = 0
        function Comando($file, $argomenti, $secondi) { $script:fatti += $argomenti; $script:Codice = $script:esito; if ($argomenti -like '--list*') { $n = @($script:fatti | Where-Object { $_ -like '--list*' }).Count; $script:elenchi[[math]::Min($n, $script:elenchi.Count) - 1] | Where-Object { $_ } } }
        $script:elenchi = @('docker-desktop', $null); Spegni-Wsl 0; Uguale ($script:fatti -join ',') '--list --running --quiet,--list --running --quiet,--shutdown' 'aspetta Docker'
        $script:fatti = @(); $script:elenchi = @('Ubuntu', 'Ubuntu'); Spegni-Wsl 0; Vero ($script:fatti -notcontains '--shutdown') 'ha spento una distribuzione in uso'
        $script:fatti = @(); $script:elenchi = @($null, $null); $script:esito = 1; Spegni-Wsl 0; Vero ($script:fatti -notcontains '--shutdown') 'ha spento senza sapere chi la usa'
    }
    Prova 'il carico della scheda viene da Windows, senza bloccare il gioco' {
        Uguale (Carico-Scheda @()) ''; Uguale (Carico-Scheda @(54, 58)) 56; Uguale (Carico-Scheda @(93.5, 94)) 100; $v = Carico-Scheda @(89.2); Vero ($v -gt 92 -and $v -lt 95) $v
        Vero ([IO.File]::ReadAllText("$qui\motore.ps1") -match '--no_console_stats --no_track_gpu') 'PresentMon misura di nuovo la scheda: ogni avvio fa uno scatto'
        $pmPrima = $script:PresentMon; $script:PresentMon = 'finto'
        try {
            & {
                function Pubblica { }; function Controlla-Presentazione { }; function Uso-3D { @{ -5 = $script:finto3D } }
                foreach ($caso in @(94, 'scheda video'), @(60, 'processore'), @($null, '')) {
                    $g = Nuova-Partita ([pscustomobject]@{ Id = -5; Nome = 'x'; Percorso = '' }); $g.Limiti = @(); $g.PmFile = "$tmp\carico.csv"; $script:finto3D = $caso[0]
                    $g.Pm = [pscustomobject]@{ HasExited = $false; ExitCode = 0 }; Misura-Fotogrammi $g; Misura-Fotogrammi $g; Uguale $g.Carico.Count $(if ($caso[0]) { 2 } else { 0 }) 'letture'
                    $cpu = if ($caso[1] -eq 'processore') { 9 } else { 1 }
                    Set-Content $g.PmFile (@('SwapChainAddress,MsBetweenPresents,MsCPUBusy') + @(1..100 | ForEach-Object { "0x1,9,$cpu"; "0x1,12,$cpu" })); $g.Pm.HasExited = $true; Misura-Fotogrammi $g
                    Uguale $g.Ms.Count 200 'fotogrammi'; Uguale $g.Campioni.Count $(if ($caso[0]) { 1 } else { 0 }) 'campioni'; if ($caso[0]) { Uguale $g.Campioni[0].Freno $caso[1] }
                }
            }
        } finally { $script:PresentMon = $pmPrima }
    }
    Prova 'nel rapporto entrano solo i controller scollegati' {
        & {
            $o = [datetime]'2026-01-01 21:07:36'
            function Eventi-Scollegamento($dal) { foreach ($x in @($o, 'USB\VID_AAAA&PID_0001\1'), @($o.AddSeconds(5), 'USB\VID_AAAA&PID_0001\1'), @($o.AddMinutes(9), 'USB\VID_BBBB&PID_0002\1'), @($o.AddMinutes(12), 'USB\VID_AAAA&PID_0001\1'), @($o, 'SWD\senza')) { [pscustomobject]@{ Ora = $x[0]; Dispositivo = $x[1] } } }
            function Segnato-Controller($v) { $v -eq 'VID_AAAA&PID_0001' }
            $t = Scollegamenti-Controller $o; Uguale $t '21:07, 21:19'
            Vero (@(Righe-Partita ([pscustomobject]@{ Controller = $t })) -like 'Controller: scollegato alle 21:07, 21:19*') 'manca nel rapporto'; Uguale @(@(Righe-Partita ([pscustomobject]@{ Controller = '' })) -like 'Controller*').Count 0
        }
        Uguale (Segnato-Controller 'VID_0000&PID_0000') $false
    }
    Prova 'verso internet c''è un solo collegamento, e parte con un clic' {
        $codice = foreach ($f in @(Get-ChildItem "$qui\src" -Include *.cs, *.xaml -Recurse) + (Get-Item "$qui\motore.ps1", "$qui\controllo.ps1", "$qui\ciclo.ps1")) { [IO.File]::ReadAllText($f.FullName) }
        $siti = @([regex]::Matches(($codice -join "`n"), 'https?://([A-Za-z0-9.-]+)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
        Uguale ($siti -join ' ') '127.0.0.1 github.com schemas.microsoft.com www.pcgamingwiki.com' 'indirizzi nel codice:'
        $righe = @(Select-String -Path "$qui\src\*.cs" -Pattern 'pcgamingwiki\.com/' -SimpleMatch:$false); Uguale $righe.Count 1 'punti che aprono PCGamingWiki:'; Vero ($righe[0].Line -match 'case "ordine:wiki"') 'deve stare nel clic del pulsante'
        Vero ([IO.File]::ReadAllText("$qui\README.md") -match 'PCGamingWiki' -and [IO.File]::ReadAllText("$qui\README.en.md") -match 'PCGamingWiki') 'il README deve dirlo'
    }
    Prova 'i collegamenti interni dei README portano a un titolo che esiste' {
        foreach ($f in 'README.md', 'README.en.md') {
            $testo = [IO.File]::ReadAllText("$qui\$f"); $titoli = @([regex]::Matches($testo, '(?m)^#{1,6} (.+?)\s*$') | ForEach-Object { ($_.Groups[1].Value.ToLowerInvariant() -replace '[^\p{L}\p{N}\- _]' -replace ' ', '-') })
            foreach ($m in [regex]::Matches($testo, '(?:href="|\]\()#([^")]+)')) { Vero ($titoli -contains [uri]::UnescapeDataString($m.Groups[1].Value)) "$f`: #$($m.Groups[1].Value)" }
        }
    }
    Prova 'le novità di questa versione sono scritte' { Vero ([IO.File]::ReadAllText("$qui\NOVITA.md") -match "(?m)^## $([regex]::Escape($Versione))\s*$") "manca «## $Versione» in NOVITA.md" }
    Prova 'FPS, 1% low e scatti giusti su dati noti' {
        $r = @('Application,SwapChainAddress,MsBetweenPresents') + @(1..990 | ForEach-Object { 'g.exe,0x1,10.0' }) + @(1..10 | ForEach-Object { 'g.exe,0x1,50.0' }) + @(1..5 | ForEach-Object { 'g.exe,0x2,500' }) + 'g.exe,0x1,NA', 'g.exe,0x1'
        Set-Content "$tmp\f.csv" $r; $f = @(Leggi-Fotogrammi "$tmp\f.csv"); Uguale $f.Count 1000; $c = Conti-Fotogrammi $f
        Uguale ([math]::Round($c.Fps, 1).ToString([cultureinfo]::InvariantCulture)) '96.2'; Uguale $c.Low1 20; Uguale $c.PeggioreMs 50; Vero ([math]::Abs($c.ScattiAlMinuto - 57.69) -lt 0.02) $c.ScattiAlMinuto
    }
    Prova 'riconosce come le immagini arrivano allo schermo' {
        Set-Content "$tmp\f.csv" (@('Application,SwapChainAddress,PresentMode,MsBetweenPresents') + @(1..20 | ForEach-Object { 'g.exe,0x1,Composed: Flip,10.0' }) + @(1..5 | ForEach-Object { 'g.exe,0x1,Hardware: Independent Flip,10.0' }) + @(1..8 | ForEach-Object { 'g.exe,0x2,Hardware: Legacy Flip,10.0' }))
        Uguale @(Leggi-Fotogrammi "$tmp\f.csv").Count 25; Uguale $script:Presentazione 'Composed: Flip'
    }
    Prova 'andatura: FPS secondo per secondo, su dati noti' {
        # 54 secondi a 100 FPS e 6 a 50: i secondi lenti sono proprio uno su dieci
        $a = Andatura ([double[]](@(1..5400 | ForEach-Object { 10 }) + @(1..300 | ForEach-Object { 20 }))); Uguale $a.Bassi 100; Uguale $a.Alti 100
        $a = Andatura ([double[]](@(1..4000 | ForEach-Object { 10 }) + @(1..1000 | ForEach-Object { 20 }))); Uguale $a.Bassi 50 'un terzo del tempo a 50:'; Uguale $a.Alti 100
        # Uno scatto di mezzo secondo abbassa un secondo solo, non tutta la partita
        $a = Andatura ([double[]](@(1..3000 | ForEach-Object { 10 }) + 500 + @(1..3000 | ForEach-Object { 10 }))); Uguale $a.Bassi 100; Uguale $a.Alti 100
        Vero ($null -eq (Andatura ([double[]]@(1..2000 | ForEach-Object { 10 })))) 'venti secondi sono pochi'; Vero ($null -eq (Andatura @())) 'vuoto'
        Vero (@(Righe-Partita ([pscustomobject]@{ FpsMedi = 90; Fps1Low = 60; FpsBassi = '62'; FpsAlti = '118' })) -contains 'Andatura: per 8 secondi su 10 tra 62 e 118 FPS') 'manca nel rapporto'; Uguale @(@(Righe-Partita ([pscustomobject]@{ FpsMedi = 90; Fps1Low = 60 })) -like 'Andatura*').Count 0 'partite vecchie:'
        $t = Measure-Command { [void](Andatura ([double[]]@(1..500000 | ForEach-Object { 10 }))) }; Vero ($t.TotalSeconds -lt 5) "mezzo milione di fotogrammi in $($t.TotalSeconds) secondi"
    }
    Prova 'limite consigliato: solo con G-Sync, due partite irregolari e nessun motivo per tacere' {
        $due = @((& $passo 60 100), (& $passo 62 104)); $t = Consiglio-Limite $due 1 $true 144; Vero ($t -like 'Gli FPS oscillano molto nelle ultime 2 partite: di solito vanno da 61 a 102.*limite a 61 FPS*') $t
        Uguale (Consiglio-Limite $due 1 $false 144) '' 'senza G-Sync:'; Uguale (Consiglio-Limite $due 0 $true 144) '' 'una partita sola:'
        Uguale (Consiglio-Limite @((& $passo 60 100), (& $passo 90 104)) 1 $true 144) '' 'ultima regolare:'; Uguale (Consiglio-Limite @((& $passo 95 104), (& $passo 60 100)) 1 $true 144) '' 'solo l''ultima irregolare:'
        Uguale (Consiglio-Limite @((& $passo 30 60), (& $passo 32 62)) 1 $true 144) '' 'troppo pochi FPS:'; Uguale (Consiglio-Limite @((& $passo 140 200), (& $passo 139 220)) 1 $true 144) '' 'già al massimo dello schermo:'
        Uguale (Consiglio-Limite @((& $passo 60 100), (& $passo 62 104 '' 'limite 60 RivaTuner')) 1 $true 144) '' 'limite già attivo:'; Uguale (Consiglio-Limite @((& $passo 60 100), (& $passo 62 104 '' 'processore' 30 40)) 1 $true 144) '' 'fotogrammi generati:'
        Uguale (Consiglio-Limite @((& $passo 60 100), (& $passo 62 104 '' 'processore' 3)) 1 $true 144) '' 'partita troppo corta:'; Uguale (Consiglio-Limite @((& $passo 60 100), (& $passo '' '')) 1 $true 144) '' 'partita vecchia:'
        # Una nota dice che qualcosa è cambiato: le partite di prima non contano più. E un altro gioco in mezzo non disturba
        Uguale (Consiglio-Limite @((& $passo 60 100), (& $passo 62 104), (& $passo 70 110 'DLSS')) 2 $true 144) '' 'dopo una nota:'
        $altro = & $passo 200 210; $altro.Gioco = 'B'; Vero (Consiglio-Limite @((& $passo 60 100 'DLSS'), $altro, (& $passo 62 104)) 2 $true 144) 'con la nota e un altro gioco in mezzo'
        # G-Sync solo a schermo intero e gioco che passa dal compositore: lì G-Sync non lavora, e un limite darebbe strappi
        $comp = { param($come) $a = & $passo 60 100; $b = & $passo 62 104; foreach ($x in $a, $b) { $x | Add-Member Presentazione $come }; @($a, $b) }
        Uguale (Consiglio-Limite (& $comp 'Composed: Flip') 1 1 144) '' 'dal compositore:'; Vero (Consiglio-Limite (& $comp 'Composed: Flip') 1 2 144) 'G-Sync anche in finestra'; Vero (Consiglio-Limite (& $comp 'Hardware: Independent Flip') 1 1 144) 'immagini dirette'; Uguale (Consiglio-Limite (& $comp 'Hardware: Independent Flip') 1 0 144) '' 'G-Sync spento:'
        # Una partita con il limite chiude il conto: quelle di prima erano un'altra situazione
        Uguale (Consiglio-Limite @((& $passo 60 100), (& $passo 60 61 '' 'limite 60'), (& $passo 62 104)) 2 $true 144) '' 'prima c''era un limite:'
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
        $p = @(Import-Csv $FilePartite -Delimiter ';'); Uguale $p.Count 2; Uguale $p[0].Titolo 'vecchio'; Uguale $p[0].Fps1Low 80; Uguale $p[1].Titolo 'Nuovo Gioco'; Vero ($p[0].PSObject.Properties['Presentazione'] -and $p[0].PSObject.Properties['Freno'] -and $p[0].PSObject.Properties['FpsBassi'] -and $p[1].PSObject.Properties['Nota']) 'manca la colonna nuova'; Remove-Item $FilePartite
    }
    $camp = { param($v, $c, $veri = 0) [pscustomobject]@{ Ms = 60000; Video = $v; Processore = $c; Veri = $veri } }
    $conta = { param($fps, $disp = 10) [pscustomobject]@{ Fps = $fps; Dispersione = $disp } }
    Prova 'il freno si riconosce dai numeri di casi veri' {
        $lim = @(Limiti-Fps @{ $NvLimite = 138 } 120 144); Uguale (($lim | ForEach-Object Fps) -join ',') '120,138,144'
        Uguale (Trova-Freno (& $camp 100 3) (& $conta 78.2 0.4) $lim) 'scheda video'; Uguale (Trova-Freno (& $camp 68 99) (& $conta 53.6 6) $lim) 'processore'
        Uguale (Trova-Freno (& $camp 98 87) (& $conta 118.1 0.9) $lim) 'limite 120 RivaTuner'; Uguale (Trova-Freno (& $camp 55 98) (& $conta 60 0.4) @()) 'limite 60'
        Uguale (Trova-Freno (& $camp 100 4) (& $conta 120 0.4) @()) 'scheda video' 'scheda piena che fa per caso 120 FPS'
        Uguale (Trova-Freno (& $camp 70 20 45) (& $conta 90) @()) 'processore' 'fotogrammi generati'; Uguale (Trova-Freno (& $camp 70 20) (& $conta 93) @()) 'misto'; Uguale (Trova-Freno $null $null @()) ''
    }
    Prova 'il limite del singolo gioco vince su quello globale, e dice dove sta' {
        $dice = { param($l) (@($l) | ForEach-Object { "$($_.Fps) $($_.Dove)" }) -join ', ' }
        Uguale (& $dice (Limiti-Fps @{ $NvLimite = 138 } 120 0 @{ $NvLimite = 60 } $null)) '60 nel profilo NVIDIA del gioco, 120 RivaTuner'
        Uguale (& $dice (Limiti-Fps @{ $NvLimite = 138 } 120 0 @{ $NvVSync = 1 } 90)) '90 nel profilo RivaTuner del gioco, 138 nel Pannello NVIDIA'
        Uguale @(Limiti-Fps @{ $NvLimite = 138 } 120 0 @{ $NvLimite = 0 } 0).Count 0 'zero nel gioco = nessun limite:'
        Uguale (Trova-Freno (& $camp 60 90) (& $conta 59.8 5) @(Limiti-Fps $null 0 144 @{ $NvLimite = 60 })) 'limite 60 nel profilo NVIDIA del gioco'
        Uguale (Limite-Profilo "[Framerate]`r`nLimit=141`r`nLimitDenominator=2`r`n[Altro]`r`nLimit=9") 70; Uguale (Limite-Profilo "[Framerate]`r`nLimit=0" $null) 0; Vero ($null -eq (Limite-Profilo "[Hooking]`r`nEnableHooking=1" $null)) 'voce assente: vale il limite globale'
        $n = Leggi-NvidiaGioco 'C:\non\esiste\playhush-prova.exe'; Vero ($null -eq $n.Gioco) 'gioco inventato'; Uguale "$($n.Globale.Count)" "$((Leggi-Nvidia).Count)" 'voci globali'
    }
    Prova 'gli FPS veri si distinguono da quelli generati, e solo se il dato è completo' {
        $t = 'SwapChainAddress,MsBetweenPresents,MsGPUBusy,MsCPUBusy,MsBetweenSimulationStart'
        Set-Content "$tmp\f.csv" (@($t) + @(1..200 | ForEach-Object { '0x1,10,7,2,20'; '0x1,10,7,2,NA' })); $f = @(Leggi-Fotogrammi "$tmp\f.csv")
        Uguale (Conti-Fotogrammi $f).Fps 100; Uguale $script:Campione.Veri 50; Uguale $script:Campione.Video 70; Uguale $script:Campione.Processore 20
        Set-Content "$tmp\f.csv" (@($t) + @(1..60 | ForEach-Object { '0x1,10,7,2,20' }) + @(1..340 | ForEach-Object { '0x1,10,7,2,NA' })); [void](Leggi-Fotogrammi "$tmp\f.csv"); Uguale $script:Campione.Veri 0
        Set-Content "$tmp\f.csv" (@($t) + @(1..200 | ForEach-Object { '0x1,10,7,2,NA' })); [void](Leggi-Fotogrammi "$tmp\f.csv"); Uguale $script:Campione.Veri 0
    }
    Prova 'un menu non decide per tutta la partita, e la memoria video piena viene prima' {
        $g = Nuova-Partita ([pscustomobject]@{ Id = -5; Nome = 'x'; Percorso = '' }); $g.Limiti = @()
        Uguale (Diagnosi $g).Freno ''
        Aggiungi-Campione $g (& $camp 50 90) (& $conta 60 0.5); 1..3 | ForEach-Object { Aggiungi-Campione $g (& $camp 60 95) (& $conta 80) }
        $d = Diagnosi $g; Uguale $d.Freno 'processore'; Uguale $d.Video 58; Uguale $d.Veri ''
        $g.VideoTotale = 12; $g.Video.Add(11.7); Uguale (Diagnosi $g).Freno 'memoria video'
        foreach ($n in 'scheda video', 'processore', 'memoria video', 'misto', 'limite 60', 'limite 120 RivaTuner', 'limite 144 dello schermo') { $s = Spiega-Freno ([pscustomobject]@{ Freno = $n }); Vero ($s.Nome -and $s.Testo) $n }
        $sf = { param($fr, $w, $o) (Spiega-Freno ([pscustomobject]@{ Freno = $fr; WattMedi = $w; LimiteWattMinimo = '220'; OccupazioneVideo = $o })).Nome }
        Uguale (& $sf 'scheda video' '109,8' '91') 'Forse la scheda video'; Uguale (& $sf 'scheda video' '205,5' '99') 'La scheda video'; Uguale (& $sf 'scheda video' '' '99') 'La scheda video' 'senza watt'
        Uguale (Spiega-Freno ([pscustomobject]@{ Freno = 'scheda video'; WattMedi = '112,3'; LimiteWattMinimo = '220'; OccupazioneVideo = '95'; FpsMedi = '73,5'; FpsVeri = '37,1' })).Nome 'Forse il processore' 'fotogrammi generati'
        Uguale (& $sf 'processore' '60' '7') 'Forse il processore'; Uguale (& $sf 'processore' '120' '68') 'Il processore'; Uguale (& $sf 'processore' '' '') 'Il processore' 'senza occupazione'
        Uguale (Spiega-Freno ([pscustomobject]@{ Freno = '' })).Nome ''; Vero ((Spiega-Freno ([pscustomobject]@{ Freno = 'limite 120 RivaTuner' })).Testo -like '*in RivaTuner*') 'dove sta il limite'
    }
    Prova 'la RAM quasi finita si dice una volta sola' {
        $g = Nuova-Partita ([pscustomobject]@{ Id = -5; Nome = 'x'; Percorso = '' }); $script:Fatto = @{}; $g.Modo = 'attiva'
        Controlla-Ram $g ((Ram-Totale) * 0.5); Uguale $g.RamPiena ''; Controlla-Ram $g 0.5; Vero ($g.RamPiena -like '* GB*') $g.RamPiena; Uguale $script:Fatto.ram.Esito 'attenzione'
        $script:Fatto = @{}; Controlla-Ram $g 0.4; Uguale $script:Fatto.Count 0
    }
    $pd = { param($fps, $low, $nota = '', $veri = '') [pscustomobject]@{ Inizio = "2026-01-01 $fps"; Gioco = 'A'; Titolo = 'A'; Modo = 'attiva'; Minuti = '30'; FpsMedi = "$fps"; Fps1Low = "$low"; FpsVeri = "$veri"; Nota = $nota } }
    Prova 'prima e dopo: dice quando la differenza è troppo piccola' {
        Uguale (Prima-Dopo @(& $pd 80 50) 0) ''; Vero ((Prima-Dopo @(& $pd 80 50 'DLSS') 0) -like '*manca una partita di prima*') 'senza prima'
        Vero ((Prima-Dopo @((& $pd 80 50), (& $pd 83 52 'DLSS')) 1) -like '*troppo piccola*FPS da 80 a 83*') 'piccola'
        Vero ((Prima-Dopo @((& $pd 80 50), (& $pd 100 65 'DLSS')) 1) -like '*sembra meglio, ma serve*') 'una per parte'
        Vero ((Prima-Dopo @((& $pd 80 50), (& $pd 81 51), (& $pd 70 45 'Ombre'), (& $pd 71 44)) 3) -like '*»: peggio.*') 'due per parte'
        Vero ((Prima-Dopo @((& $pd 80 50), (& $pd 90 51), (& $pd 85 50 'Ombre'), (& $pd 95 52)) 3) -like '*troppo piccola*') 'valori mescolati'
        Vero ((Prima-Dopo @((& $pd 80 50 '' 40), (& $pd 82 50 'FG' 60)) 1) -like '*FPS da 40 a 60*') 'FPS veri'
        # La nota di prima chiude il confronto: conta solo l'ultimo cambiamento
        Vero ((Prima-Dopo @((& $pd 200 150), (& $pd 80 50 'uno'), (& $pd 81 50 'due')) 2) -like '*FPS da 80 a 81*') 'due note'
    }
    Prova 'la nota si salva nel file giusto, senza formule e senza perdere righe' {
        & $riga 'A' 'attiva' 80 | Export-Csv $FilePartite -Delimiter ';' -NoTypeInformation -Encoding UTF8; & $riga 'B' 'attiva' 70 | Export-Csv $FilePartite -Append -Delimiter ';' -NoTypeInformation -Encoding UTF8
        Scrivi-Nota '2026-01-01 21:00|B' "=cmd|' /C calc'!A0`r`nè; `"così`""; $p = @(Import-Csv $FilePartite -Delimiter ';' -Encoding UTF8); Uguale $p.Count 2; Uguale $p[0].Nota ''; Uguale $p[1].Nota "cmd|' /C calc'!A0 è; `"così`""; Uguale $p[1].Fps1Low 70
        Scrivi-Nota '2026-01-01 21:00|B' ('x' * 300); Uguale @(Import-Csv $FilePartite -Delimiter ';')[1].Nota.Length 120; Errore { Scrivi-Nota 'altro|C' 'x' } 'partita non trovata'; Remove-Item $FilePartite
    }
    Prova 'il nome del gioco si può scrivere a mano' { $Cfg.titoli = @('emulatore = Gioco: il ritorno'); Uguale (Titolo-Gioco 'D:\x\emulatore.exe' 'emulatore') 'Gioco: il ritorno'; Uguale (Titolo-Gioco 'D:\x\altro.exe' 'altro') 'altro'; $Cfg.titoli = @() }
    Prova 'con più schede NVIDIA sceglie quella dello schermo, poi quella con più memoria' {
        $S = [PlayHush.Schede]; Uguale $S::Scegli(@($false, $true), @(24, 12)) 1 'schermo'; Uguale $S::Scegli(@($true, $true), @(8, 12)) 1 'memoria'; Uguale $S::Scegli(@($false, $false), @(8, 12)) 1 'senza schermo'
        Uguale $S::Scegli(@($true, $true), @(12, 12)) 0 'uguali'; Uguale $S::Scegli(@($false, $false), @(-1, 8)) 1 'la prima non risponde'; Uguale $S::Scegli(@(), @()) -1 'nessuna'
    }
    Prova 'memoria video: v2, e la v1 se il driver è vecchio' {
        $F = [PlayHush.FintaScheda]; Uguale $F::Leggi('nuova', $true, 3) '2700 in 3' 'v2'; Uguale $F::Leggi('manca', $true, 3) '2985 in 1' 'senza v2, cercata una volta sola:'
        Uguale $F::Leggi('rotta', $true, 1) '2985 in 1' 'v2 con errore'; Uguale $F::Leggi('manca', $false, 1) 'niente' 'nessuna delle due'
    }
    Prova 'il motore legge dal driver e usa nvidia-smi solo se serve, sulla stessa scheda' {
        # Le funzioni finte valgono solo qui dentro
        $script:chiesti = @()
        function Comando($file, $argomenti) { $script:chiesti += $file; $script:Codice = 0; '30.5, 100.00, 100.00, 40, 1024, 24576, 5, Scheda A, Disabled, 0x111110DE, 00000000:01:00.0'; '[N/A], [N/A], [N/A], 40, 1, 99999, 0, Scheda B, Enabled, 0x222210DE, 00000000:02:00.0'; '120.25, 200.00, 220.00, 60, 6144, 12288, 97, Scheda C, Enabled, 0x333310DE, 00000000:03:00.0' }
        function Scheda-Nvml { $x = New-Object PlayHush.StatoScheda; $x.Watt = 76.543; $x.Limite = 220; $x.LimiteFabbrica = 220; $x.UsataGB = 2.6361; $x.TotaleGB = 11.9941; $x.Codice = '0x278310DE'; $x }
        $s = Stato-Scheda; Uguale $s.Watt 76.54; Uguale $s.UsataGB 2.64; Uguale $s.TotaleGB 11.99; Uguale $s.Codice '0x278310DE'; Uguale $script:chiesti.Count 0 'programmi avviati:'
        function Scheda-Nvml { }
        $s = Stato-Scheda; Uguale $script:chiesti.Count 1; Uguale $s.Nome 'Scheda C'; Uguale $s.Watt 120.25; Uguale $s.LimiteFabbrica 220; Uguale $s.UsataGB 6; Uguale $s.Bus '00000000:03:00.0'
        function Comando { $script:Codice = -1 }; Uguale (Stato-Scheda) '' 'senza scheda'
    }
    Prova 'sulla scheda vera driver e nvidia-smi danno gli stessi numeri' {
        $n = Scheda-Nvml   # senza scheda NVIDIA, come su GitHub, non c'è niente da confrontare
        for ($i = 0; $n -and $i -lt 4; $i++) {
            $a = Stato-Scheda; $b = & { function Scheda-Nvml { }; Stato-Scheda }; $vicini = [math]::Abs($a.UsataGB - $b.UsataGB) -lt 0.1
            Uguale $a.Nome $b.Nome; Uguale $a.Codice $b.Codice; Uguale $a.Bus $b.Bus; Uguale $a.Limite $b.Limite; Uguale $a.LimiteFabbrica $b.LimiteFabbrica; Uguale $a.TotaleGB $b.TotaleGB
            if ($vicini) { break }; if ($i -eq 3) { throw "memoria usata: $($a.UsataGB) contro $($b.UsataGB) GB" }
        }
    }
    Prova 'tra due PresentMon vince il più recente' { Vero ((Versione-PresentMon 'C:\a 9.9\PresentMon-2.10.0-x64.exe') -gt (Versione-PresentMon 'C:\PresentMon-2.3.1-x64.exe')) 'ordine'; Uguale (Versione-PresentMon 'C:\PresentMon.exe') '0.0' }
    Prova '«alterna» cambia modo a ogni partita dello stesso gioco' {
        $Cfg.modo = 'alterna'; Uguale (Scegli-Modo 'A') 'attiva'
        & $riga 'A' 'attiva' 80 | Export-Csv $FilePartite -Delimiter ';' -NoTypeInformation -Encoding UTF8; Uguale (Scegli-Modo 'A') 'osserva'; Uguale (Scegli-Modo 'B') 'attiva'; Remove-Item $FilePartite; $Cfg.modo = 'attiva'
    }

    }
    $exe = "$tmp\PlayHush.exe"
    if ($Parte -eq 'programma') {
    'Programma'
    Prova 'si compila con quello che c''è in Windows, con la versione giusta' { $r = & "$qui\compila.ps1" -Uscita $exe; Vero (Test-Path $exe) "$r"; Uguale (Get-Item $exe).VersionInfo.FileVersion "$Versione.0"; Vero ($r -notmatch 'warning') "$r" }
    Prova 'tutte le pagine si disegnano, tema scuro e chiaro, in italiano e in inglese' {
        $giri = foreach ($l in 'it', 'en') { foreach ($t in '', ' --chiaro') { $n = "$l$($t.Trim())"; $p = Start-Process $exe "--foto `"$tmp\foto-$l`" --lingua $l$t" -PassThru -RedirectStandardError "$tmp\$n.txt"; [void]$p.Handle; [pscustomobject]@{ P = $p; Nome = $n } } }
        foreach ($x in $giri) { if (-not $x.P.WaitForExit(60000)) { $x.P.Kill(); throw "bloccato: $($x.Nome)" }; Uguale (Get-Content "$tmp\$($x.Nome).txt" -Raw) '' "errori $($x.Nome)" }
        foreach ($l in 'it', 'en') { Uguale @(Get-ChildItem "$tmp\foto-$l\*.png" | Where-Object Length -gt 15000).Count 22 $l }
    }
    Prova 'in inglese nella finestra non resta niente in italiano' {
        # Restano com'erano solo i nomi propri, le date e i programmi inventati dei dati di esempio
        Uguale @(Get-ChildItem "$tmp\foto-en\mancanti*.txt").Count 2 'elenchi dei testi rimasti in italiano (uno per tema):'
        $resto = @(Get-Content "$tmp\foto-en\mancanti*.txt" -Encoding UTF8 | Sort-Object -Unique | Where-Object { $_ -notmatch '^(PlayHush|llm-7b|converter|cloudsync|Example .*|example \(78%|\d+ \w{3}, [\d:]+)$' }); Uguale ($resto -join ' | ') ''
    }
    Prova 'si installa, si aggiorna e si toglie senza lasciare niente' {
        $b = "$tmp\inst"; $dati = "$b\Locale\PlayHush"; $qui2 = "$b\Locale\Programs\PlayHush\PlayHush.exe"; [void](New-Item -ItemType Directory -Force $dati); Set-Content "$dati\config.json" '{}'; Set-Content "$dati\partite.csv" 'x'; Set-Content "$dati\mio.txt" 'x'
        $fai = { param($chi, $cosa) $p = Start-Process $chi "--base `"$b`" $cosa" -PassThru; [void]$p.Handle; if (-not $p.WaitForExit(30000)) { $p.Kill(); throw "bloccato: $cosa" }; Uguale $p.ExitCode 0 $cosa }
        $voce = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\PlayHushProva'
        try {
            # La seconda volta trova una versione vecchia e i resti di un aggiornamento interrotto
            & $fai $exe '--installa'; foreach ($f in '', '.nuovo', '.vecchio') { Set-Content "$qui2$f" 'versione vecchia' }; & $fai $exe '--installa'; Uguale (@(Get-ChildItem (Split-Path $qui2)).Name -join ',') 'PlayHush.exe' 'nella cartella del programma:'
            Uguale (Get-FileHash $qui2).Hash (Get-FileHash $exe).Hash 'copia'; Vero (Test-Path "$b\Menu\PlayHush.lnk") 'menu Start'; Vero (-not (Test-Path "$b\Avvio\PlayHush.lnk")) 'avvio automatico non chiesto'
            Uguale (Get-ItemProperty $voce).DisplayVersion $Versione; Vero ((Get-ItemProperty $voce).UninstallString -like '*--disinstalla') 'comando per togliere'
            & $fai $qui2 '--disinstalla --silenzioso'
            Aspetta { -not (Test-Path (Split-Path $qui2)) } 20 'programma tolto'; Vero (-not (Test-Path "$b\Menu\PlayHush.lnk")) 'menu rimasto'; Vero (-not (Test-Path $voce)) 'voce rimasta'; Vero (Test-Path "$dati\partite.csv") 'le partite dovevano restare'
            & $fai $exe '--installa'; & $fai $exe '--disinstalla --silenzioso --tutto'
            Uguale (@(Get-ChildItem $dati).Name -join ',') 'mio.txt' 'nella cartella dei dati resta solo ciò che non è nostro:'; Vero (-not (Test-Path $qui2)) 'programma rimasto'
        } finally { Remove-Item $voce -ErrorAction SilentlyContinue }
    }
    Prova 'installato di nuovo mentre è aperto: si chiude, si aggiorna e riparte; in partita non si disturba' {
        $b = "$tmp\inst2"; $dati = "$b\dati"; $qui2 = "$b\Locale\Programs\PlayHush\PlayHush.exe"; [void](New-Item -ItemType Directory -Force $dati); Set-Content "$dati\config.json" '{"lingua":"it","modo":"osserva"}'   # la prova legge il registro in italiano, anche su un Windows in inglese
        $arg = "--base `"$b`" --dati `"$dati`" --prova nessun-gioco-$PID"; $voce = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\PlayHushProva'
        $fai = { param($cosa) $p = Start-Process $exe "$arg $cosa" -PassThru; [void]$p.Handle; if (-not $p.WaitForExit(120000)) { $p.Kill(); throw "bloccato: $cosa" }; Uguale $p.ExitCode 0 $cosa }
        $aperti = { @(Get-CimInstance Win32_Process -Filter "Name='PlayHush.exe'" | Where-Object { $_.ExecutablePath -eq $qui2 } | ForEach-Object { [int]$_.ProcessId }) }
        $avvii = { @(Get-Content "$dati\game-watch.log" -Encoding UTF8 -ErrorAction SilentlyContinue | Where-Object { $_ -match ' Avvio v' }).Count }
        try {
            & $fai '--installa'; Start-Sleep -Milliseconds 500; Uguale (& $aperti).Count 0 'era chiuso, resta chiuso:'
            $p1 = Start-Process $qui2 "$arg --nascosto" -PassThru; [void]$p1.Handle
            # Se non parte, la prova dice anche com'è finita: sui server di GitHub non si può andare a guardare
            try { Aspetta { (& $avvii) -eq 1 } 90 'la copia installata non parte' } catch { throw "$($_.Exception.Message); processo $(if ($p1.HasExited) { "uscito con $($p1.ExitCode)" } else { 'ancora aperto' }); registro: $((Get-Content "$dati\game-watch.log" -Encoding UTF8 -ErrorAction SilentlyContinue) -join ' / '); file: $((Get-ChildItem $dati -Recurse).Name -join ', ')" }
            # Aperto e fermo: la copia vecchia esce da sola e ne parte una nuova
            Set-Content "$qui2.segno" 'x'; & $fai '--installa'; Aspetta { $p1.HasExited } 5 'la copia vecchia doveva essere già uscita'
            Aspetta { (& $avvii) -eq 2 -and (& $aperti).Count -eq 1 } 40 'non è ripartito'; $p2 = (& $aperti)[0]; Vero ($p2 -ne $p1.Id) 'è rimasta la copia vecchia'
            Vero ((Get-Content "$dati\game-watch.log" -Encoding UTF8) -match 'Programma chiuso') 'la copia vecchia doveva chiudere con ordine'
            # In partita: il file si cambia, ma chi sta lavorando non viene chiuso
            Set-Content "$dati\in-gioco.flag" '{}'; & $fai '--installa'; Start-Sleep -Seconds 2
            Uguale ((& $aperti) -join ',') "$p2" 'in partita doveva restare la stessa copia:'; Uguale (Get-FileHash $qui2).Hash (Get-FileHash $exe).Hash 'il file nuovo doveva comunque arrivare:'
        } finally { foreach ($id in (& $aperti)) { Stop-Process -Id $id -Force -ErrorAction SilentlyContinue }; Remove-Item $voce -ErrorAction SilentlyContinue }
    }
    # Caricato dalla memoria: il file resta libero
    $lib = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($exe))
    Prova 'se l''aggiornamento non riesce resta la versione di prima' {
        $I = $lib.GetType('PlayHush.Installazione'); $f = "$tmp\scambio.exe"; $nuovo = [Text.Encoding]::ASCII.GetBytes('nuova'); $solo = { (@(Get-ChildItem "$f*").Name | Sort-Object) -join ',' }
        $I::Sostituisci($nuovo, $f); Uguale ([IO.File]::ReadAllText($f)) 'nuova' 'prima volta'; Uguale (& $solo) 'scambio.exe'
        [IO.File]::WriteAllText($f, 'vecchia'); $I::Sostituisci($nuovo, $f); Uguale ([IO.File]::ReadAllText($f)) 'nuova' 'sostituita'; Uguale (& $solo) 'scambio.exe'
        [IO.File]::WriteAllText($f, 'vecchia'); $chiuso = [IO.File]::Open($f, 'Open', 'Read', 'Read')
        try { $fallita = $false; try { $I::Sostituisci($nuovo, $f) } catch { $fallita = $true }; Vero $fallita 'doveva fallire: il file è in uso' } finally { $chiuso.Dispose() }
        Uguale ([IO.File]::ReadAllText($f)) 'vecchia' 'dopo l''errore'; Uguale (& $solo) 'scambio.exe' 'resti:'
    }
    Prova 'gli errori del motore si annotano subito e una volta sola' {
        $visti = New-Object Collections.Generic.List[string]; $annota = [Delegate]::CreateDelegate([Action[string]], $visti, 'Add'); $p = [powershell]::Create()
        try {
            $lib.GetType('PlayHush.Programma').GetMethod('Ascolta').Invoke($null, @($p, $annota))
            [void]$p.AddScript({ param($visti) 1..3 | ForEach-Object { Write-Error "guasto`nfinto" }; Get-Item 'C:\non-esiste-1' -ErrorAction SilentlyContinue; try { throw 'gestito' } catch { }; $visti.Add('ancora al lavoro'); Get-Item 'C:\non-esiste-2' }).AddArgument($visti); [void]$p.Invoke()
        } finally { $p.Dispose() }
        Uguale $visti.Count 3 ($visti -join ' | '); Vero ($visti[0] -like 'motore: guasto finto (riga *)') $visti[0]; Uguale $visti[1] 'ancora al lavoro' 'non è arrivato subito:'; Vero ($visti[2] -like '*non-esiste-2*') $visti[2]
    }
    Prova 'la vedetta si ferma e non lascia handle aperti' {
        $ponte = [Activator]::CreateInstance($lib.GetType('PlayHush.Ponte')); $campo = $lib.GetType('PlayHush.Vedetta').GetField('ferma', [Reflection.BindingFlags]'NonPublic,Instance')
        foreach ($i in 1..5) { $v = $ponte.Osserva(-5, 50, 0.5, 2); $h = $campo.GetValue($v).SafeWaitHandle; Uguale $h.IsClosed $false 'al lavoro:'; $v.Ferma(); Aspetta { $h.IsClosed } 5 'handle chiuso'; $v.Ferma() }
    }
    Prova 'il permesso per gli FPS accetta solo un utente' {
        foreach ($s in 'S-1-5-32-544', 'S-1-1-0', 'Administrators', 'S-1-5-21-1 /add') { $p = Start-Process $exe "--permesso-fps `"$s`"" -PassThru; [void]$p.Handle; Vero ($p.WaitForExit(15000)) 'bloccato'; Uguale $p.ExitCode 87 $s }
    }

    }
    if ($Parte -eq 'giro') {
        'Giro completo con un finto gioco'
        $null = & "$qui\compila.ps1" -Uscita $exe
        # Copie di ping con nomi unici, così le prove non scambiano altri programmi per i loro
        # Gioco e programma di sfondo stanno in due cartelle diverse: chi sta in quella del gioco (o sotto) è di famiglia, e la sua RAM non si tocca
        $nomeG = "fintogioco$PID"; $nomeF = "fintofondo$PID"; [void](New-Item -ItemType Directory "$tmp\sfondo", "$tmp\gioco1"); $exeG = "$tmp\gioco1\$nomeG.exe"; Copy-Item "$env:WINDIR\System32\ping.exe" $exeG; Copy-Item "$env:WINDIR\System32\ping.exe" "$tmp\sfondo\$nomeF.exe"
        $d = "$tmp\giro"; [void](New-Item -ItemType Directory $d)
        $cfgGiro = "{`"lingua`":`"it`",`"intervalloSecondi`":1,`"attesaRipristino`":4,`"notificaFine`":false,`"sfondo`":{`"attivo`":false},`"ollama`":{`"indirizzo`":`"http://127.0.0.1:9`"},`"comfyui`":{`"azione`":`"niente`"},`"rallentaSempre`":[`"$nomeF`"],`"alleggerisciRam`":[`"$nomeF`",`"$nomeG`"],`"potenza`":{`"controlla`":false}}"
        Set-Content "$d\config.json" $cfgGiro
        $avvia = { Start-Process $exe "--nascosto --prova $nomeG --dati `"$d`"" -PassThru }
        $fondo = Start-Process "$tmp\sfondo\$nomeF.exe" '-n 600 127.0.0.1' -WindowStyle Hidden -PassThru; $fondo.PriorityClass = 'Normal'
        $reg = { Get-Content "$d\game-watch.log" -Encoding UTF8 -ErrorAction SilentlyContinue }
        $classe = { "$((Get-Process -Id $fondo.Id).PriorityClass)" }
        $w = $null; $g = $null
        try {
            Prova 'entra in gioco, aspetta e ripristina' {
                $g = Start-Process $exeG '-n 300 127.0.0.1' -WindowStyle Hidden -PassThru; $script:w = & $avvia
                Aspetta { (& $classe) -eq 'Idle' } 40 'priorità abbassata'; Aspetta { (& $reg) -like '*RAM libera*' } 15 'RAM alleggerita'
                Vero ((& $reg) -like "*RAM: non tocco $nomeG, perché è il gioco*") 'il gioco è tra i programmi da alleggerire: andava saltato e detto nel registro'
                Stop-Process -Id $g.Id; Aspetta { Test-Path "$d\partite.csv" } 15 'rapporto'
                Uguale (& $classe) 'Idle' 'durante l''attesa resta tutto fermo:'; Aspetta { -not (Test-Path "$d\in-gioco.flag") } 15 'ripristino'; Uguale (& $classe) 'Normal'
                $r = @(Import-Csv "$d\partite.csv" -Delimiter ';'); Uguale $r.Count 1; Uguale $r[0].Gioco $nomeG; Uguale $r[0].Modo 'attiva'; Uguale $r[0].Titolo $nomeG
            }
            Prova 'gioco riavviato subito: non ripristina a metà' {
                $n = @((& $reg) -like '*Ripristino completato*').Count
                $g = Start-Process $exeG '-n 300 127.0.0.1' -WindowStyle Hidden -PassThru; Aspetta { (& $classe) -eq 'Idle' } 15 'secondo ingresso'; Start-Sleep 1
                Stop-Process -Id $g.Id; Aspetta { @(Import-Csv "$d\partite.csv" -Delimiter ';').Count -eq 2 } 15 'secondo rapporto'
                $script:g = Start-Process $exeG '-n 300 127.0.0.1' -WindowStyle Hidden -PassThru; Aspetta { @((& $reg) -like '*GIOCO rilevato*').Count -eq 3 } 10 'terzo ingresso'
                Start-Sleep 5; Uguale @((& $reg) -like '*Ripristino completato*').Count $n; Uguale (& $classe) 'Idle'
            }
            Prova 'programma interrotto a metà gioco: al riavvio rimette a posto' {
                Stop-Process -Id $script:w.Id -Force; Stop-Process -Id $script:g.Id; Vero (Test-Path "$d\in-gioco.flag") 'manca lo stato su disco'; Uguale (& $classe) 'Idle'
                $script:w = & $avvia; Aspetta { -not (Test-Path "$d\in-gioco.flag") } 40 'ripristino'; Uguale (& $classe) 'Normal'
            }
            Prova 'in sola osservazione non tocca niente' {
                Stop-Process -Id $script:w.Id -Force; (Get-Content "$d\config.json") -replace '^\{', '{"modo":"osserva",' | Set-Content "$d\config.json"; $script:w = & $avvia
                $script:g = Start-Process $exeG '-n 300 127.0.0.1' -WindowStyle Hidden -PassThru; Aspetta { (& $reg) -like '*modo osserva*GIOCO*' -or (& $reg) -like '*GIOCO rilevato*modo osserva*' } 40 'ingresso'; Start-Sleep 3
                Uguale (& $classe) 'Normal'; Uguale (Test-Path "$d\in-gioco.flag") $false; Stop-Process -Id $script:g.Id; Aspetta { @(Import-Csv "$d\partite.csv" -Delimiter ';' | Where-Object Modo -eq 'osserva').Count -eq 1 } 15 'rapporto'
            }
            Prova 'chi disturba viene frenato in pochi secondi, poi torna tutto com''era' {
                # Il disturbatore sta in un'altra cartella: chi sta in quella del gioco è di famiglia e non si tocca.
                # Il giro normale è ogni 60 secondi: a reagire può essere solo la vedetta. Soglie basse, così basta un disturbo piccolo
                Stop-Process -Id $script:w.Id -Force; $d2 = "$tmp\giro2"; [void](New-Item -ItemType Directory $d2, "$tmp\gioco2", "$tmp\altro2"); Copy-Item $exeG "$tmp\gioco2"; $nomeB = "fintopeso$PID"
                (Get-Content "$d\config.json") -replace '"modo":"osserva",', '' -replace '"intervalloSecondi":1', '"intervalloSecondi":60,"letturePerEntrare":1,"bilanciamento":{"cpuTotaleMinima":1,"coreMinimi":1}' | Set-Content "$d2\config.json"
                Add-Type -TypeDefinition 'using System; using System.Threading; class P { static void Main() { for (int i = 0; i < 3; i++) new Thread(delegate() { while (true) { } }) { IsBackground = true }.Start(); Thread.Sleep(60000); } }' -OutputAssembly "$tmp\altro2\$nomeB.exe" -OutputType WindowsApplication
                $script:g = Start-Process "$tmp\gioco2\$nomeG.exe" '-n 300 127.0.0.1' -WindowStyle Hidden -PassThru; $script:w = Start-Process $exe "--nascosto --prova $nomeG --dati `"$d2`"" -PassThru; [void]$script:w.Handle
                $reg2 = { Get-Content "$d2\game-watch.log" -Encoding UTF8 -ErrorAction SilentlyContinue }; Aspetta { (& $reg2) -like '*GIOCO rilevato*' } 40 'ingresso'; Start-Sleep 4
                $peso = Start-Process "$tmp\altro2\$nomeB.exe" -PassThru; $peso.PriorityClass = 'Normal'   # sui server di GitHub nasce già sotto il normale, e sembrerebbe frenato
                try {
                    $tutti = "$($peso.ProcessorAffinity)"; $o = [Diagnostics.Stopwatch]::StartNew(); while ((Get-Process -Id $peso.Id).PriorityClass -eq 'Normal' -and $o.Elapsed.TotalSeconds -lt 20) { Start-Sleep -Milliseconds 100 }
                    Vero ($o.Elapsed.TotalSeconds -lt 12) "frenato dopo $([math]::Round($o.Elapsed.TotalSeconds, 1)) secondi"
                    Vero (@((Get-Content "$d2\in-gioco.flag" -Raw | ConvertFrom-Json).priorita.id) -contains $peso.Id) 'manca nel ricordo su disco'; Aspetta { (& $reg2) -like "*Bilanciamento: $nomeB*" } 5 'registro'
                    $esci = New-Object Threading.EventWaitHandle $false, 'AutoReset', 'PlayHushProvaEsci'; [void]$esci.Set(); $esci.Dispose(); Vero ($script:w.WaitForExit(30000)) 'non si chiude'
                    Uguale (Get-Process -Id $peso.Id).PriorityClass 'Normal' 'dopo:'; Uguale (Get-Process -Id $peso.Id).ProcessorAffinity $tutti 'core dopo:'; Uguale (Test-Path "$d2\in-gioco.flag") $false 'ricordo dopo:'
                    Uguale (@((& $reg2) -match ' errore|Vedetta ferma') -join ' | ') '' 'errori:'
                } finally { Stop-Process -Id $peso.Id -Force -ErrorAction SilentlyContinue; Stop-Process -Id $script:g.Id -Force -ErrorAction SilentlyContinue }
            }
            Prova 'Windows si spegne a metà partita: salva la partita e rimette a posto solo al prossimo avvio' {
                $d3 = "$tmp\giro3"; [void](New-Item -ItemType Directory $d3); Set-Content "$d3\config.json" $cfgGiro; $reg3 = { Get-Content "$d3\game-watch.log" -Encoding UTF8 -ErrorAction SilentlyContinue }
                $avvia3 = { $p = Start-Process $exe "--nascosto --prova $nomeG --dati `"$d3`"" -PassThru; [void]$p.Handle; $p }; Uguale (& $classe) 'Normal' 'prima:'
                $script:g = Start-Process $exeG '-n 300 127.0.0.1' -WindowStyle Hidden -PassThru; $script:w = & $avvia3
                Aspetta { (& $classe) -eq 'Idle' } 40 'priorità abbassata'; Vero (Test-Path "$d3\in-gioco.flag") 'manca lo stato su disco'; Start-Sleep 2
                # Lo stesso ordine che arriva quando Windows si spegne (qui senza spegnere il PC)
                $spegni = New-Object Threading.EventWaitHandle $false, 'AutoReset', 'PlayHushProvaSpegni'; [void]$spegni.Set(); $spegni.Dispose(); $o = [Diagnostics.Stopwatch]::StartNew()
                Vero ($script:w.WaitForExit(15000)) 'non si chiude'; Vero ($o.Elapsed.TotalSeconds -lt 4) "ci ha messo $([math]::Round($o.Elapsed.TotalSeconds, 1)) secondi: Windows ne concede circa 4"
                Uguale (Test-Path "$d3\in-gioco.flag") $true 'il ricordo resta su disco:'; Uguale (& $classe) 'Idle' 'niente rimesso a posto adesso:'
                $r = @(Import-Csv "$d3\partite.csv" -Delimiter ';'); Uguale $r.Count 1 'partita salvata:'; Uguale $r[0].Gioco $nomeG
                Vero ((& $reg3) -like '*Windows si spegne: rimetto a posto al prossimo avvio') 'manca la riga nel registro'; Uguale @((& $reg3) -like '*Ripristino completato*').Count 0 'ripristini fatti allo spegnimento:'
                # Al prossimo avvio, senza il gioco, torna tutto com'era
                Stop-Process -Id $script:g.Id; $script:w = & $avvia3; Aspetta { -not (Test-Path "$d3\in-gioco.flag") } 40 'ripristino al riavvio'; Uguale (& $classe) 'Normal' 'dopo il riavvio:'
                Uguale @(Import-Csv "$d3\partite.csv" -Delimiter ';').Count 1 'partite dopo il riavvio:'; Uguale (@((& $reg3) -match ' errore') -join ' | ') '' 'errori:'
            }
            Prova 'PresentMon è incluso e si estrae da solo' { Uguale (Get-FileHash "$d\PresentMon-2.6.1-x64.exe").Hash (Get-FileHash "$qui\terzi\PresentMon-2.6.1-x64.exe").Hash; Vero (Test-Path "$d\PresentMon-LICENSE.txt") 'licenza'; Vero ((& $reg) -like '*PresentMon trovato*') 'non trovato' }
            Prova 'nessun errore nel registro' { $e = @((& $reg) -like '* errore*'); Uguale $e.Count 0 ($e -join ' | ') }
        } finally { foreach ($p in $script:w, $script:g, $fondo) { if ($p) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }; Get-Process $nomeG -ErrorAction SilentlyContinue | Stop-Process -Force }
        if ($script:no) { foreach ($x in $d, "$tmp\giro2", "$tmp\giro3") { if (Test-Path "$x\game-watch.log") { "Registro del giro ($(Split-Path $x -Leaf)):"; Get-Content "$x\game-watch.log" -Encoding UTF8 | ForEach-Object { "    $_" } } } }
    }
} finally { Start-Sleep -Milliseconds 500; Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
"`n$($script:ok) prove riuscite, $($script:no) fallite"
exit $script:no
