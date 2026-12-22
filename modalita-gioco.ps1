# Modalità Gioco AI: quando avvii un gioco toglie l'AI locale dalla scheda video, misura la partita e poi rimette tutto a posto.
#   Uso normale:                      lo avvia il collegamento creato da installa.ps1
#   Diagnosi, non tocca niente:       modalita-gioco.ps1 -Diagnosi
#   Finto gioco, per le prove:        modalita-gioco.ps1 -Prova PING -Dati C:\cartella-di-prova
param(
    [string]$Dati = "$env:LOCALAPPDATA\ModalitaGiocoAI",
    [string]$Prova = '',
    [switch]$Diagnosi
)
$ErrorActionPreference = 'Continue'
. "$PSScriptRoot\motore.ps1"
. "$PSScriptRoot\rapporto.ps1"

[void](New-Item -ItemType Directory -Force $Dati)
$Dati        = (Resolve-Path -LiteralPath $Dati).ProviderPath
$FileConfig  = "$Dati\config.json"
$FileLog     = "$Dati\game-watch.log"
$FilePartite = "$Dati\partite.csv"
$FileStato   = "$Dati\in-gioco.flag"      # esiste = si sta giocando
$FileMemorie = "$Dati\memoria-giochi.json"

try { $Cfg = Leggi-Config $FileConfig } catch {
    Scrivi "Non parto: $($_.Exception.Message)"
    if ($Diagnosi -or $Prova) { throw }
    Add-Type -AssemblyName System.Windows.Forms
    [void][Windows.Forms.MessageBox]::Show("$($_.Exception.Message)`n`nFile: $FileConfig", 'Modalità Gioco AI')
    exit 1
}
$script:Cartelle = Trova-CartelleGiochi
$script:PresentMon = Trova-PresentMon

if ($Diagnosi) {
    $u = Uso-3D; $t = Cerca-Gioco $u; $s = Stato-Scheda
    "Modalità Gioco AI $Versione - modo $($Cfg.modo)"
    "Gioco adesso:       $(if ($t) { "$($t.Nome) ($($t.Uso)%)" } else { 'nessuno' })"
    "Scheda video:       $(if ($s) { "$($s.UsataGB) GB usati su $($s.TotaleGB), limite $($s.Limite) W (minimo accettato $(Watt-Minimi $s) W)" } else { 'nvidia-smi non disponibile: niente controllo di potenza e temperatura' })"
    "RAM libera:         $(Ram-Libera) GB"
    "Misura fotogrammi:  $(if ($script:PresentMon) { $script:PresentMon } else { 'PresentMon non trovato: niente FPS nel rapporto' })"
    "Contenitori Docker: $(if ($Cfg.contenitoriDocker) { $Cfg.contenitoriDocker -join ', ' } else { 'nessuno' })"
    'Cartelle di giochi:'; $script:Cartelle | ForEach-Object { "  $_" }
    exit
}

# Una sola copia alla volta (le prove ne hanno una loro)
$unico = New-Object Threading.Mutex($false, $(if ($Prova) { 'ModalitaGiocoAIProva' } else { 'ModalitaGiocoAI' }))
try { if (-not $unico.WaitOne(0)) { exit } } catch [Threading.AbandonedMutexException] { }
# Resta a priorità normale: se si mettesse in fondo alla fila, col processore carico si sveglierebbe tardi proprio quando serve

# ---------- Icona vicino all'orologio ----------
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
function Disegna-Icona($colore) {
    $b = New-Object Drawing.Bitmap 32, 32; $d = [Drawing.Graphics]::FromImage($b); $d.SmoothingMode = 'AntiAlias'
    $d.FillEllipse((New-Object Drawing.SolidBrush ([Drawing.ColorTranslator]::FromHtml($colore))), 1, 1, 30, 30)
    $d.FillPolygon([Drawing.Brushes]::White, [Drawing.Point[]]@((New-Object Drawing.Point 12, 8), (New-Object Drawing.Point 25, 16), (New-Object Drawing.Point 12, 24)))
    $d.Dispose(); [Drawing.Icon]::FromHandle($b.GetHicon())
}
$icone = @{ pronta = Disegna-Icona '#10b981'; gioco = Disegna-Icona '#f97316'; pausa = Disegna-Icona '#6b7280' }
$script:Icona = New-Object Windows.Forms.NotifyIcon
$script:Pausa = $false; $script:Esci = $false
$menu = New-Object Windows.Forms.ContextMenuStrip
$voceStato = $menu.Items.Add('Pronta'); $voceStato.Enabled = $false
[void]$menu.Items.Add('-')
$menu.Items.Add('Apri il rapporto').add_Click({ try { Start-Process (Crea-Rapporto $FilePartite "$Dati\rapporto.html") } catch { Avvisa "Rapporto non creato: $($_.Exception.Message)" } })
$voceModo = New-Object Windows.Forms.ToolStripMenuItem 'Modo'
foreach ($m in @(@('attiva', 'Attiva: libera il PC e misura'), @('osserva', 'Osserva: misura e basta'), @('alterna', 'Alterna: una partita sì e una no'))) {
    $v = New-Object Windows.Forms.ToolStripMenuItem $m[1]; $v.Tag = $m[0]
    $v.add_Click({ param($chi) try { Salva-Modo $chi.Tag } catch { Avvisa "Modo non cambiato: $($_.Exception.Message)" } })
    [void]$voceModo.DropDownItems.Add($v)
}
[void]$menu.Items.Add($voceModo)
$menu.Items.Add('Apri la configurazione').add_Click({ if (-not (Test-Path -LiteralPath $FileConfig)) { Copy-Item "$PSScriptRoot\config.esempio.json" $FileConfig }; Start-Process notepad.exe "`"$FileConfig`"" })
$menu.Items.Add('Apri il registro').add_Click({ Start-Process notepad.exe "`"$FileLog`"" })
$vocePausa = $menu.Items.Add('Pausa'); $vocePausa.add_Click({ $script:Pausa = -not $script:Pausa; $vocePausa.Checked = $script:Pausa; Aggiorna-Icona })
$menu.Items.Add('Esci').add_Click({ $script:Esci = $true })
$script:Icona.ContextMenuStrip = $menu

function Salva-Modo($modo) {
    if (-not (Test-Path -LiteralPath $FileConfig)) { Copy-Item "$PSScriptRoot\config.esempio.json" $FileConfig }
    Scrivi-Modo $FileConfig $modo
    $Cfg.modo = $modo; Scrivi "Modo cambiato: $modo (vale dalla prossima partita)"; Aggiorna-Icona
}
function Aggiorna-Icona {
    $testo = if ($gioco) { "In gioco: $($gioco.Nome)" } elseif ($script:Pausa) { 'In pausa' } elseif ($chiusoAlle) { 'Gioco chiuso, tra poco ripristino' } else { 'Pronta' }
    $script:Icona.Icon = if ($gioco) { $icone.gioco } elseif ($script:Pausa) { $icone.pausa } else { $icone.pronta }
    $script:Icona.Text = "Modalità Gioco AI - $testo".Substring(0, [math]::Min(63, "Modalità Gioco AI - $testo".Length)); $voceStato.Text = $testo
    foreach ($v in $voceModo.DropDownItems) { $v.Checked = $v.Tag -eq $Cfg.modo }
}
# Aspetta tenendo vivo il menu
function Attendi($secondi) { $fine = (Get-Date).AddSeconds($secondi); while ((Get-Date) -lt $fine -and -not $script:Esci) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 250 } }

# ---------- Ciclo principale ----------
$gioco = $null; $sopra = 0; $chiusoAlle = $null
if ((Test-Path -LiteralPath $FileLog) -and (Get-Item -LiteralPath $FileLog).Length -gt 1MB) { Move-Item -LiteralPath $FileLog "$FileLog.vecchio" -Force }
Get-ChildItem "$Dati\fotogrammi-*.csv" -ErrorAction SilentlyContinue | Remove-Item -ErrorAction SilentlyContinue   # campioni rimasti da uno spegnimento
Scrivi "Avvio v$Versione, modo $($Cfg.modo), PresentMon $(if ($script:PresentMon) { 'trovato' } else { 'non trovato' })$(if ($Prova) { " - PROVA con $Prova" })"
Aggiorna-Icona; $script:Icona.Visible = $true

while (-not $script:Esci) {
    try {
        if ($gioco) {
            # Solo ID e nome, presi dall'elenco di Windows: il gioco non viene aperto
            $vivo = Get-Process -Id $gioco.Id -ErrorAction SilentlyContinue
            if (-not $vivo -or $vivo.ProcessName -ne $gioco.Nome) {
                Scrivi 'Gioco chiuso'
                $finito = $gioco; $gioco = $null; $sopra = 0; $chiusoAlle = Get-Date
                Finisci-Partita $finito; Aggiorna-Icona
            } else {
                Misura-Fotogrammi $gioco
                if ($gioco.Modo -eq 'attiva') { Bilancia $gioco }
                if (((Get-Date) - $gioco.UltimoControllo).TotalSeconds -ge 60) {
                    $uso = Uso-3D
                    Controllo-Minuto $gioco $uso
                    $altro = if ($uso[$gioco.Id] -lt 10) { Cerca-Gioco $uso }
                    if ($altro -and $altro.Id -ne $gioco.Id) {
                        # Era la finestra di avvio: il gioco vero è un altro programma
                        Scrivi "Passo da $($gioco.Nome) a $($altro.Nome)"
                        $finito = $gioco; $gioco = $null; Finisci-Partita $finito
                        $gioco = Nuova-Partita $altro; Entra-In-Gioco $gioco "$($altro.Nome) ($($altro.Uso)%)"; Aggiorna-Icona
                    } elseif (((Get-Date) - $gioco.UltimoUso).TotalMinutes -ge $Cfg.minutiFermo) {
                        Scrivi "Gioco aperto ma fermo da $($Cfg.minutiFermo) minuti"
                        $finito = $gioco; $gioco = $null; $sopra = 0; Finisci-Partita $finito; Aggiorna-Icona
                    }
                }
            }
        } elseif (-not $script:Pausa) {
            $trovato = Cerca-Gioco (Uso-3D)
            if ($trovato) { $sopra++ } else { $sopra = 0 }
            if ($trovato -and ($trovato.Noto -or $sopra -ge $Cfg.letturePerEntrare)) {
                try { $Cfg = Leggi-Config $FileConfig; $script:Cartelle = Trova-CartelleGiochi } catch { Avvisa "$($_.Exception.Message). Uso la configurazione di prima." }
                $chiusoAlle = $null
                $gioco = Nuova-Partita $trovato
                Aggiorna-Icona
                Entra-In-Gioco $gioco "$($trovato.Nome) ($($trovato.Uso)%$(if ($trovato.Noto) { ', cartella di giochi' }))"
            }
        }
        # Fuori dal gioco ma con il file ancora lì: c'è un ripristino da fare (o da riprovare)
        if (-not $gioco -and $sopra -eq 0 -and (-not $chiusoAlle -or ((Get-Date) - $chiusoAlle).TotalSeconds -ge $Cfg.attesaRipristino)) {
            if ($chiusoAlle) { $chiusoAlle = $null; Aggiorna-Icona }
            if (Test-Path -LiteralPath $FileStato) { $null = Ripristina }
        }
    } catch { Scrivi "errore: $($_.Exception.Message) (riga $($_.InvocationInfo.ScriptLineNumber))" }
    Attendi $Cfg.intervalloSecondi
}

if ($gioco) { Finisci-Partita $gioco }
if (Test-Path -LiteralPath $FileStato) { $null = Ripristina }
Scrivi 'Chiusa dal menu'
$script:Icona.Visible = $false; $script:Icona.Dispose()
