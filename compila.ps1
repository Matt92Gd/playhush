# Crea PlayHush.exe con il compilatore già presente in Windows (.NET Framework 4.8): non serve installare niente.
#   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\compila.ps1
param([string]$Uscita = "$PSScriptRoot\PlayHush.exe")
$ErrorActionPreference = 'Stop'
$net = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319"; $src = "$PSScriptRoot\src"
$tmp = Join-Path ([IO.Path]::GetTempPath()) "playhush-compila-$PID"; [void](New-Item -ItemType Directory -Force $tmp)
try {
    # La versione sta scritta in un posto solo: motore.ps1
    $versione = [regex]::Match([IO.File]::ReadAllText("$PSScriptRoot\motore.ps1"), "\`$Versione = '([\d.]+)'").Groups[1].Value
    if (-not $versione) { throw 'versione non trovata in motore.ps1' }
    Set-Content "$tmp\Versione.cs" "[assembly: System.Reflection.AssemblyVersion(`"$versione.0`")]`n[assembly: System.Reflection.AssemblyFileVersion(`"$versione.0`")]" -Encoding UTF8
    Add-Type -Path "$src\Icona.cs" -ReferencedAssemblies System.Drawing; [IO.File]::WriteAllBytes("$tmp\icona.ico", [PlayHush.Icona]::Ico([PlayHush.Umore]::Marchio, [int[]](16, 20, 24, 32, 48, 64, 128, 256)))
    # PresentMon deve essere proprio quello pubblicato da Intel
    if ((Get-FileHash "$PSScriptRoot\terzi\PresentMon-2.6.1-x64.exe").Hash -ne '809C339627136CB618B1C702A330045614D90BED42A9A4C74F0D817D8142845A') { throw 'PresentMon diverso da quello ufficiale' }
    $ps = (Get-ChildItem "$env:WINDIR\Microsoft.NET\assembly\GAC_MSIL\System.Management.Automation\*\System.Management.Automation.dll" | Select-Object -First 1).FullName
    $argomenti = @('/nologo', '/target:winexe', '/platform:x64', '/optimize+', '/codepage:65001', '/warn:4', "/out:$Uscita", "/win32icon:$tmp\icona.ico", "/win32manifest:$src\app.manifest",
        "/lib:$net\WPF", '/r:PresentationFramework.dll,PresentationCore.dll,WindowsBase.dll', "/r:$net\System.Xaml.dll", "/r:$ps", '/r:System.dll,System.Core.dll,System.Drawing.dll,System.Windows.Forms.dll,System.Management.dll,System.Web.Extensions.dll,Microsoft.CSharp.dll',
        "/resource:$PSScriptRoot\motore.ps1,motore.ps1", "/resource:$PSScriptRoot\controllo.ps1,controllo.ps1", "/resource:$PSScriptRoot\ciclo.ps1,ciclo.ps1", "/resource:$src\Finestra.xaml,Finestra.xaml", "/resource:$src\Inglese.txt,Inglese.txt", "/resource:$PSScriptRoot\terzi\PresentMon-2.6.1-x64.exe,PresentMon-2.6.1-x64.exe", "/resource:$PSScriptRoot\terzi\PresentMon-LICENSE.txt,PresentMon-LICENSE.txt", "$tmp\Versione.cs") + @(Get-ChildItem "$src\*.cs" | ForEach-Object FullName)
    & "$net\csc.exe" $argomenti
    if ($LASTEXITCODE -ne 0) { throw "compilazione fallita: $LASTEXITCODE" }
    "Creato $Uscita (versione $versione, $([math]::Round((Get-Item $Uscita).Length / 1KB)) KB)"
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
