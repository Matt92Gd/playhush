# PlayHush: Controllo PC, dischi USB e impostazioni NVIDIA. Come motore.ps1 non fa niente da solo: si carica subito dopo.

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
# Quando Windows l'ha visto arrivare l'ultima volta
function Arrivo-Usb($id) {
    $e = Get-CimInstance Win32_PnPEntity -Filter "DeviceID='$($id.Replace('\', '\\'))'" -ErrorAction Stop
    (Invoke-CimMethod -InputObject $e -MethodName GetDeviceProperties -Arguments @{ devicePropertyKeys = [string[]]@('DEVPKEY_Device_LastArrivalDate') } -ErrorAction Stop).deviceProperties[0].Data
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
        $ultimo = (@($v) + @($r) | Sort-Object Ora | Select-Object -Last 1).Ora; $rientro = 0
        # Sparito e tornato in pochi secondi: di solito non è una mano
        if ($v -and ($v | Sort-Object Ora | Select-Object -Last 1).Ora -eq $ultimo) { $s = try { ((Arrivo-Usb $nome) - $ultimo).TotalSeconds } catch { -1 }; if ($s -ge 0 -and $s -le 10) { $rientro = [int][math]::Max(1, [math]::Round($s)) } }
        [pscustomobject]@{ Lettera = $d.Lettera; Nome = $d.Nome; Scollegamenti = $v.Count; Errori = $r.Count; Ultimo = $ultimo; Rientro = $rientro }
    }
}
function Testo-Disco($d) {
    $volte = if ($d.Scollegamenti -eq 1) { 'una volta' } else { "$($d.Scollegamenti) volte" }; $errori = if ($d.Errori -eq 1) { 'un errore' } else { "$($d.Errori) errori" }
    $cosa = if ($d.Scollegamenti -and $d.Errori) { "si è scollegato $volte e ha dato $errori" } elseif ($d.Errori) { "ha dato $errori" } else { "si è scollegato $volte" }
    "$($d.Nome) ($($d.Lettera):) $cosa negli ultimi 7 giorni, l'ultima volta il $($d.Ultimo.ToString('dd/MM')) alle $($d.Ultimo.ToString('HH:mm'))$(if ($d.Rientro) { ", ed è tornato da solo dopo $(if ($d.Rientro -eq 1) { 'un secondo' } else { "$($d.Rientro) secondi" }). Così in fretta di solito è colpa di cavo, porta o disco: cambia prima il cavo, poi la porta USB. Un gioco installato qui può bloccarsi." } else { ". Se non l'hai staccato tu, prova un'altra porta USB e un altro cavo: un gioco installato qui può bloccarsi." })"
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

# ---------- Scritture su disco dei programmi NVIDIA: sola lettura ----------
# Alcuni driver scrivono di continuo su un file di log e consumano l'SSD. Si guarda quanto scrivono, non la versione: vale anche per i driver futuri.

$ScrittureTroppe = 1   # GB all'ora. Di norma sono pochi MB o decine di MB, con il difetto dei driver 621.14 e 621.24 diversi GB
function Scritture-Nvidia {
    $p = Get-CimInstance Win32_Process -Filter "Name LIKE 'nvcontainer%' OR Name LIKE 'nvdisplay%' OR Name LIKE 'nvidia%'" -Property ProcessId, Name, CreationDate, WriteTransferCount -ErrorAction Stop
    @{ Ora = Get-Date; Righe = @($p | Where-Object CreationDate | ForEach-Object { [pscustomobject]@{ Chiave = "$($_.ProcessId)|$($_.CreationDate.Ticks)"; Nome = $_.Name -replace '\.exe$'; Nato = $_.CreationDate; GB = $_.WriteTransferCount / 1GB } }) }
}
# GB all'ora per programma, tra due letture. Chi è nato in mezzo parte da zero. Meno di 10 minuti non dicono niente
function Ritmo-Scritture($prima, $dopo) {
    $ore = ($dopo.Ora - $prima.Ora).TotalHours; if ($ore -lt 1 / 6) { return }
    $era = @{}; foreach ($r in $prima.Righe) { $era[$r.Chiave] = $r.GB }
    foreach ($g in $dopo.Righe | Group-Object Nome) { [pscustomobject]@{ Nome = $g.Name; GBOra = ($g.Group | ForEach-Object { $_.GB - [double]$era[$_.Chiave] } | Measure-Object -Sum).Sum / $ore } }
}
function Driver-Nvidia {
    $v = "$((Get-CimInstance Win32_VideoController -Property Name, DriverVersion -ErrorAction SilentlyContinue | Where-Object Name -like '*NVIDIA*' | Select-Object -First 1).DriverVersion)" -replace '\D'
    if ($v.Length -ge 5) { $v.Substring($v.Length - 5).Insert(3, '.') } else { '?' }   # 32.0.16.2147 -> 621.47
}
function Voce-Scritture($ritmo, $driver) {
    $x = @($ritmo | Where-Object GBOra -ge $ScrittureTroppe | Sort-Object { $_.Nome -notlike 'NVDisplay*' }, { -$_.GBOra })[0]
    if (-not $x) { return @{ Esito = 'ok'; Testo = "Normali: circa $([math]::Max(1, [math]::Round(($ritmo | Measure-Object GBOra -Sum).Sum * 1024))) MB all'ora con il driver $driver." } }
    $quanto = "$($x.Nome) scrive circa $([math]::Round($x.GBOra, 1)) GB all'ora con il driver $driver"
    # Il contenitore del driver non ha niente di grande da scrivere. Gli altri sì, quando registrano il gioco
    if ($x.Nome -like 'NVDisplay*') { @{ Esito = 'attenzione'; Testo = "$quanto. È troppo, e consuma l'SSD senza motivo: cerca un driver più recente, oppure torna a quello che usavi prima." } }
    else { @{ Esito = 'info'; Testo = "$quanto. Se registri il gioco o usi il Replay immediato è normale. Altrimenti prova a spegnere l'overlay nell'app NVIDIA." } }
}
# Una lettura all'ora, mai mentre si gioca. Avvisa una volta sola, e solo per il driver
$script:ScrittureNv = $null; $script:RitmoNv = $null; $script:ScrittureAvvisate = $false
function Controlla-Scritture {
    if ($script:ScrittureNv -and ((Get-Date) - $script:ScrittureNv.Ora).TotalHours -lt 1) { return }
    $prima = $script:ScrittureNv; $script:ScrittureNv = @{ Ora = Get-Date; Righe = @() }   # anche se la lettura fallisce si riprova tra un'ora
    $script:ScrittureNv = Scritture-Nvidia; if (-not $prima) { return }
    $script:RitmoNv = @(Ritmo-Scritture $prima $script:ScrittureNv)
    if ($script:ScrittureAvvisate -or -not $script:RitmoNv) { return }
    $v = Voce-Scritture $script:RitmoNv (Driver-Nvidia)
    if ($v.Esito -eq 'attenzione') { $script:ScrittureAvvisate = $true; Avvisa $v.Testo }
}

# ---------- Schermo e scheda NVIDIA ----------

# Impostazioni globali del Pannello NVIDIA: @{ codice = valore }. Mancano quelle mai cambiate. $null senza driver NVIDIA.
function Leggi-Nvidia {
    if (-not ('PlayHush.Nvidia' -as [type])) { return $null }
    try { $r = [PlayHush.Nvidia]::Impostazioni() } catch { return $null }
    if (-not $r) { return $null }
    $h = @{}; foreach ($k in $r.Keys) { $h[[int]$k] = [int]$r[$k] }; return $h
}
# Impostazioni globali e profilo del gioco in una lettura sola. Il profilo serve a sapere se il gioco ha un limite suo: non si scrive mai
function Leggi-NvidiaGioco($percorso) {
    $r = @{ Globale = $null; Gioco = $null }; if (-not ('PlayHush.Nvidia' -as [type])) { return $r }
    try { $due = [PlayHush.Nvidia]::ConGioco("$percorso") } catch { return $r }
    $i = 0; foreach ($n in 'Globale', 'Gioco') { if ($due[$i]) { $r[$n] = @{}; foreach ($k in $due[$i].Keys) { $r[$n][[int]$k] = [int]$due[$i][$k] } }; $i++ }
    return $r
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
# Senza gioco: il limite globale, 0 se non c'è. Con il percorso di un gioco: quello del suo profilo, $null se non ne ha uno
function Limite-RivaTuner($gioco = '') {
    $manca = if ($gioco) { $null } else { 0 }; $file = if ($gioco) { "$(Split-Path $gioco -Leaf).cfg" } else { 'Global' }
    if (-not (Get-Process RTSS -ErrorAction SilentlyContinue)) { return $manca }
    foreach ($c in Cartelle-RivaTuner) {
        if (-not (Test-Path -LiteralPath "$c\Profiles\Global")) { continue }
        if (-not (Test-Path -LiteralPath "$c\Profiles\$file")) { return $manca }
        return Limite-Profilo ([IO.File]::ReadAllText("$c\Profiles\$file")) $manca
    }
    return $manca
}
function Limite-Profilo($testo, $manca = 0) {
    $f = Sezione-Ini $testo 'Framerate'; $n = Numero $f.Limit; $d = Numero $f.LimitDenominator
    if ($null -eq $n) { return $manca }
    [math]::Round($n / $(if ($d) { $d } else { 1 }))
}

function Avvisi-Schermo($hz, $nv, $mpoSpento, $rivaTuner, $ultima) {
    $e = { param($nome, $esito, $testo, $apri = '') [pscustomobject]@{ Nome = $nome; Esito = $esito; Testo = $testo; Apri = $apri; Obiettivo = '' } }
    $gsync = Modo-Gsync $nv; $dati = 0; $composto = $gsync -eq 1 -and $ultima -and $ultima.Presentazione -like 'Composed*' -and $ultima.Presentazione -notlike '*Independent*'
    if ($composto) {
        # «Ottimizzazioni per i giochi in finestra» serve solo ai giochi che copiano l'immagine: con Flip il pulsante porterebbe a un'impostazione che non risolve
        & $e 'G-Sync' 'attenzione' "È attivo solo a schermo intero, ma nell'ultima partita ($($ultima.Titolo)) le immagini passavano dal compositore di Windows: probabilmente G-Sync non lavorava. Prova lo schermo intero esclusivo nel gioco$(if ($mpoSpento) { ', oppure riattiva MPO, che su questo PC è spento' }). L'avviso riguarda quella partita e si aggiorna dopo la prossima." $(if ($ultima.Presentazione -like '*Copy*') { 'ms-settings:display-advancedgraphics-default' } else { '' }); $dati++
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

# ---------- Stabilità: si legge quello che Windows ha già annotato, solo aprendo Controllo PC ----------

function Eventi-Stabilita($dal) {
    $da = $dal.ToUniversalTime().ToString('s', [Globalization.CultureInfo]::InvariantCulture) + 'Z'
    # Una lettura sola per tutto. I nomi stanno nel filtro: così va bene anche se un driver non è installato
    $x = "*[System[TimeCreated[@SystemTime>='$da'] and ((Provider[@Name='nvlddmkm'] and EventID=153) or (Provider[@Name='Display'] and EventID=4101) or (Provider[@Name='Microsoft-Windows-WHEA-Logger'] and (Level=1 or Level=2 or Level=3)) or (Provider[@Name='Microsoft-Windows-Kernel-Power'] and EventID=41) or (Provider[@Name='Microsoft-Windows-Resource-Exhaustion-Detector'] and EventID=2004))]]"
    try { $righe = @(Get-WinEvent -LogName System -FilterXPath $x -ErrorAction Stop) } catch { if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { throw }; return }
    foreach ($r in $righe) {
        $tipo = switch ($r.ProviderName) { 'Microsoft-Windows-WHEA-Logger' { if ($r.Level -eq 3) { 'corretto' } else { 'hardware' } } 'Microsoft-Windows-Kernel-Power' { if ([int64]$r.Properties[0].Value) { 'blu' } else { 'spento' } } 'Microsoft-Windows-Resource-Exhaustion-Detector' { 'memoria' } default { 'video' } }
        [pscustomobject]@{ Tipo = $tipo; Ora = $r.TimeCreated; Chi = $(if ($tipo -eq 'memoria' -and -not $chi) { $chi = Chi-Occupava $r.ToXml(); $chi }) }   # basta il più recente, che è il primo
    }
}
# Nell'avviso di memoria finita Windows scrive i programmi che ne tenevano di più
function Chi-Occupava($xml) {
    $p = foreach ($n in ([xml]$xml).SelectNodes("//*[local-name()='ProcessInfo']/*")) { if ($n.Name -and "$($n.CommitCharge)" -ne '0') { [pscustomobject]@{ Nome = "$($n.SelectSingleNode("*[local-name()='Name']").InnerText)" -replace '\.exe$'; GB = [double]$n.CommitCharge / 1GB } } }
    @($p | Where-Object Nome | Group-Object Nome | ForEach-Object { [pscustomobject]@{ Nome = $_.Name; GB = ($_.Group | Measure-Object GB -Sum).Sum } } | Sort-Object GB -Descending | Select-Object -First 3 | ForEach-Object { "$($_.Nome) $([math]::Round($_.GB, 1)) GB" }) -join ', '
}
function Voci-Stabilita($eventi) {
    $chi = ($eventi | Where-Object { $_.Chi } | Sort-Object Ora -Descending | Select-Object -First 1).Chi
    $casi = @(
        @{ T = 'memoria'; N = 'Memoria quasi finita'; Testo = "Windows ha quasi esaurito RAM e file di paging insieme: i programmi possono chiudersi da soli.$(if ($chi) { " Ne tenevano di più: $chi." })" }
        @{ T = 'video'; N = 'Blocchi del driver video'; Testo = 'Se la scheda video è spinta oltre i valori di fabbrica, abbassa le frequenze.' }
        @{ T = 'blu'; N = 'Schermate blu'; Testo = 'Se hai cambiato frequenze, tensioni o memoria, torna ai valori di prima.' }
        @{ T = 'hardware'; N = 'Errori hardware'; Testo = 'Windows ha segnalato un problema di processore, memoria o PCIe.' }
        @{ T = 'corretto'; N = 'Errori hardware corretti'; Testo = 'Il PC li ha corretti da solo: contano solo se aumentano.' }
        @{ T = 'spento'; N = 'Spegnimenti improvvisi'; Testo = 'Può essere la corrente, il tasto tenuto premuto o un blocco.' }
    )
    $male = foreach ($c in $casi) {
        # Lo stesso problema può essere annotato più volte nello stesso minuto
        $q = @($eventi | Where-Object { $_.Tipo -eq $c.T } | Group-Object { $_.Ora.ToString('yyyyMMddHHmm') }); if (-not $q) { continue }
        $ultima = ($q.Group.Ora | Measure-Object -Maximum).Maximum
        [pscustomobject]@{ Nome = $c.N; Esito = $(if ($c.T -eq 'corretto' -or ($c.T -eq 'spento' -and $q.Count -eq 1)) { 'info' } else { 'attenzione' }); Testo = "Negli ultimi 7 giorni: $(if ($q.Count -eq 1) { 'una volta' } else { "$($q.Count) volte" }), l'ultima il $($ultima.ToString("dd'/'MM' alle 'HH':'mm")). $($c.Testo)" }
    }
    if ($male) { $male } else { [pscustomobject]@{ Nome = 'Stabilità del PC'; Esito = 'ok'; Testo = 'Nessun blocco, schermata blu o errore hardware negli ultimi 7 giorni.' } }
}
# Memoria impegnata adesso. Il file di paging spento è un problema solo se lo spazio manca davvero: se è pieno adesso o se Windows si è già lamentato
function Voce-Impegno($m, $finita) {
    $piena = $m.Impegno -ge 90; $senza = -not $m.PagingGB; if (-not $piena -and -not $senza) { return }
    $testo = $(if ($piena) { "I programmi aperti ne impegnano $($m.ImpegnataGB) GB su $($m.MassimoGB). Chiudine qualcuno pesante prima di giocare." } else { 'Il file di paging è spento.' }) + $(if (-not $senza) { '' } elseif ($piena) { ' Il file di paging è spento: riaccenderlo dà più spazio.' } else { ' Con tanta RAM può bastare, ma se un gioco si chiude da solo prova a lasciarlo gestire a Windows.' })
    [pscustomobject]@{ Nome = 'Memoria impegnata'; Esito = $(if ($senza -and ($piena -or $finita)) { 'attenzione' } else { 'info' }); Testo = $testo }
}

# Pianificazione GPU con accelerazione hardware (HAGS): se ne parla solo quando cambia qualcosa per questo PC. $stato: 1 accesa, 0 spenta, -1 non si sa
function Voce-Hags($stato, $nome, $totaleGB, $partite) {
    $generati = $nome -match 'GeForce RTX [45]0\d0'   # le schede con la Frame Generation di NVIDIA, che la richiede (guida di Streamline)
    if ($stato -eq 0 -and $generati) { return [pscustomobject]@{ Nome = 'Pianificazione GPU (HAGS)'; Esito = 'info'; Testo = 'È spenta. La Frame Generation di NVIDIA la richiede: se la usi, accendila e riavvia.' } }
    if ($stato -ne 1 -or -not $totaleGB -or $totaleGB -gt 8.5) { return }
    $piena = @($partite | Select-Object -Last 10 | Where-Object Freno -eq 'memoria video')[-1]; if (-not $piena) { return }
    [pscustomobject]@{ Nome = 'Pianificazione GPU (HAGS)'; Esito = 'info'; Testo = "È accesa, e può occupare un po' di memoria video. Con $($piena.Titolo) la memoria video si è riempita: abbassa prima le texture; se non basta, prova una partita con questa voce spenta.$(if ($generati) { ' Senza, la Frame Generation non funziona.' })" }
}

# Programmi che svuotano di continuo la memoria in cui Windows tiene pronti i file
$PulitoriRam = @{ 'Intelligent standby list cleaner*' = 'ISLC'; 'memreduct*' = 'Mem Reduct'; 'WiseMemoryOptimi*' = 'Wise Memory Optimizer'; 'CleanMem*' = 'CleanMem' }
function Pulitori-Accesi($nomi) { foreach ($k in $PulitoriRam.Keys) { if (@($nomi) -like $k) { $PulitoriRam[$k] } } }
function Riavvio-InSospeso { (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') -or (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') }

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
    $partite = @(if (Test-Path -LiteralPath $FilePartite) { Import-Csv -LiteralPath $FilePartite -Delimiter ';' -Encoding UTF8 }); $ultima = $partite | Where-Object { $_.Presentazione } | Select-Object -Last 1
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
    if ($s -and 'PlayHush.Hags' -as [type]) { $x = Voce-Hags ([PlayHush.Hags]::Leggi($s.Nome)) $s.Nome $s.TotaleGB $partite; if ($x) { & $e $x.Nome $x.Esito $x.Testo 'ms-settings:display-advancedgraphics-default' } }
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
    if ($nv) {
        # Meglio il confronto con l'ultima lettura; se è troppo vicina quello dell'ora prima; altrimenti la media da quando sono accesi
        $w = Scritture-Nvidia; $ritmo = if ($script:ScrittureNv) { @(Ritmo-Scritture $script:ScrittureNv $w) }; if (-not $ritmo) { $ritmo = $script:RitmoNv }
        if (-not $ritmo -and $w.Righe) { $ritmo = @(Ritmo-Scritture @{ Ora = ($w.Righe | Measure-Object Nato -Minimum).Minimum; Righe = @() } $w) }
        if ($ritmo) { $x = Voce-Scritture $ritmo (Driver-Nvidia); & $e 'Scritture del driver NVIDIA' $x.Esito $x.Testo }
    }
    $usb = @(Dischi-Usb | Where-Object { Disco-Con-Giochi $_.Lettera })
    if ($usb) {
        $male = @(Problemi-Dischi $usb | Where-Object { $_.Scollegamenti -or $_.Errori })
        if ($male) { & $e 'Dischi USB con giochi' 'attenzione' (($male | ForEach-Object { Testo-Disco $_ }) -join "`n") } else { & $e 'Dischi USB con giochi' 'ok' "$(($usb | ForEach-Object { "$($_.Lettera):" }) -join ', ') nessuno scollegamento e nessun errore negli ultimi 7 giorni." }
    }
    $ev = @()
    try { $ev = @(Eventi-Stabilita (Get-Date).AddDays(-7)); foreach ($x in Voci-Stabilita $ev) { & $e $x.Nome $x.Esito $x.Testo } } catch { & $e 'Stabilità del PC' 'info' 'Il registro eventi di Windows non si è potuto leggere.' }
    $x = Voce-Impegno (Stato-Memoria) (@($ev | Where-Object Tipo -eq 'memoria').Count -gt 0); if ($x) { & $e $x.Nome $x.Esito $x.Testo }
    $p = @(Pulitori-Accesi (Get-Process).ProcessName | Sort-Object)
    if ($p) { & $e 'Pulizia della memoria' 'info' "È acceso $($p -join ', '): svuota la memoria in cui Windows tiene pronti i file, che così vanno riletti dal disco. Se la RAM ti basta, prova a giocare senza." }
    if (Riavvio-InSospeso) { & $e 'Aggiornamenti di Windows' 'info' 'Un aggiornamento aspetta il riavvio: meglio farlo prima di giocare.' 'ms-settings:windowsupdate' }
    $permesso = if ('PlayHush.Permessi' -as [type]) { [PlayHush.Permessi]::StatoFps() } else { 0 }
    if (-not $script:PresentMon) { & $e 'Misura degli FPS' 'info' 'PresentMon non trovato: il rapporto non avrà gli FPS.' }
    elseif ($permesso -eq 2) { & $e 'Misura degli FPS' 'info' 'Manca il permesso di Windows per leggere i fotogrammi. Si dà una volta sola e vale dopo un riavvio.' 'ordine:permessoFps' }
    elseif ($permesso -eq 1) { & $e 'Misura degli FPS' 'info' 'Permesso dato: riavvia il PC per usarlo.' }
    else { & $e 'Misura degli FPS' 'ok' 'Pronta: a ogni partita vedrai FPS e scatti.' }
    if ($nv) { Consigli-Nvidia $nv $hz; Ritorno-Nvidia $nv }
}
