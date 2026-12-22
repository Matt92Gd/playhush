# Prepara la cartella dei dati, crea il collegamento di avvio automatico e avvia il programma. Non servono permessi di amministratore.
param([string]$Dati = "$env:LOCALAPPDATA\ModalitaGiocoAI", [string]$Avvio = [Environment]::GetFolderPath('Startup'), [switch]$NonAvviare)
$ErrorActionPreference = 'Stop'
[void](New-Item -ItemType Directory -Force $Dati)
if (-not (Test-Path -LiteralPath "$Dati\config.json")) { Copy-Item -LiteralPath "$PSScriptRoot\config.esempio.json" "$Dati\config.json" }
Get-ChildItem -LiteralPath $PSScriptRoot -File | Unblock-File
$c = (New-Object -ComObject WScript.Shell).CreateShortcut("$Avvio\Modalita Gioco AI.lnk")
$c.TargetPath = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
$c.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSScriptRoot\modalita-gioco.ps1`" -Dati `"$Dati`""
$c.WorkingDirectory = $PSScriptRoot; $c.WindowStyle = 7; $c.Description = 'Modalità Gioco AI'; $c.Save()
if (-not $NonAvviare) { Start-Process "$Avvio\Modalita Gioco AI.lnk" }
"Fatto. Configurazione e rapporti: $Dati"
"Non spostare questa cartella: il collegamento di avvio punta qui. Se la sposti, riesegui Installa.bat."
