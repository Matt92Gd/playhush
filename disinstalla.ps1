# Toglie l'avvio automatico e chiude il programma. Configurazione e rapporti restano: li cancelli tu, se vuoi.
param([string]$Avvio = [Environment]::GetFolderPath('Startup'))
$lnk = "$Avvio\Modalita Gioco AI.lnk"
if (-not (Test-Path -LiteralPath $lnk)) { "Non risulta installato: manca $lnk"; return }
$argomenti = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk).Arguments
$dati = if ($argomenti -match '-Dati "([^"]+)"') { $Matches[1] } else { "$env:LOCALAPPDATA\ModalitaGiocoAI" }
if (Test-Path -LiteralPath "$dati\in-gioco.flag") { 'Modalità gioco attiva: chiudi il gioco, aspetta un paio di minuti e riprova, così viene rimesso tutto a posto.'; return }
# Solo la copia avviata da questo collegamento
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -and $_.CommandLine.Contains($argomenti) } | ForEach-Object { Stop-Process -Id $_.ProcessId }
Remove-Item -LiteralPath $lnk
"Fatto. I tuoi dati restano in $dati"
