# Rapporto delle partite: legge partite.csv e crea una pagina HTML che non ha bisogno di Internet.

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
        [pscustomobject]@{ Gioco = $g.Name; Con = Mediana $con; Senza = Mediana $senza; Differenza = $diff; Esito = $esito }
    }
}

function Crea-Rapporto($csv, $html, $titolo = 'Le tue partite') {
    $partite = @(if (Test-Path -LiteralPath $csv) { Import-Csv -LiteralPath $csv -Delimiter ';' -Encoding UTF8 })
    $e = { param($t) [Net.WebUtility]::HtmlEncode("$t") }
    $massimo = [math]::Max(1, (@($partite | ForEach-Object { Numero $_.FpsMedi }) | Measure-Object -Maximum).Maximum)
    $righe = foreach ($p in ($partite | Select-Object -Last 200 | Sort-Object Inizio -Descending)) {
        $fps = Numero $p.FpsMedi; $low = Numero $p.Fps1Low
        $barra = if ($fps) { '<div class="barra"><i style="width:{0}%"></i><b style="width:{1}%"></b></div>' -f [int](100 * $fps / $massimo), [int](100 * $low / $massimo) }
        "<tr><td>$(& $e $p.Inizio)</td><td><strong>$(& $e $p.Gioco)</strong></td><td><span class='m $(& $e $p.Modo)'>$(& $e $p.Modo)</span></td><td class=n>$(& $e $p.Minuti)</td><td class=n>$(& $e $p.FpsMedi)</td><td class=n>$(& $e $p.Fps1Low)</td><td>$barra</td><td class=n>$(& $e $p.ScattiAlMinuto)</td><td class=n>$(& $e $p.MemoriaVideoMassimaGB)</td><td class=n>$(& $e $p.WattMedi)</td><td class=n>$(& $e $p.GradiMassimi)</td></tr>"
    }
    if (-not $righe) { $righe = '<tr><td colspan=11>Ancora nessuna partita: gioca e torna qui.</td></tr>' }
    $conf = foreach ($c in Confronta-Partite $partite) {
        $d = if ($null -ne $c.Differenza) { ('{0:+0.0;-0.0;0}%' -f $c.Differenza) } else { '–' }
        "<tr><td><strong>$(& $e $c.Gioco)</strong></td><td class=n>$(if ($null -ne $c.Con) { $c.Con.ToString('0.0') })</td><td class=n>$(if ($null -ne $c.Senza) { $c.Senza.ToString('0.0') })</td><td class=n>$(& $e $d)</td><td>$(& $e $c.Esito)</td></tr>"
    }
    if (-not $conf) { $conf = '<tr><td colspan=5>Serve almeno una partita di 5 minuti con i fotogrammi misurati.</td></tr>' }
    $pagina = @"
<!DOCTYPE html><html lang="it"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Modalità Gioco AI</title><style>
:root{color-scheme:light dark;--s:#f6f7f9;--c:#fff;--t:#1b1f27;--g:#667085;--l:#e4e7ec;--a:#f97316;--b:#0f9f77}
@media(prefers-color-scheme:dark){:root{--s:#12151b;--c:#1b2029;--t:#e8eaee;--g:#98a2b3;--l:#2b323e;--b:#2cc295}}
body{margin:0;padding:32px 24px;background:var(--s);color:var(--t);font:15px/1.5 "Segoe UI",system-ui,sans-serif}main{max-width:1180px;margin:auto}
h1{font-size:26px;margin:0 0 4px}h2{font-size:18px;margin:32px 0 6px}p{margin:0 0 12px;color:var(--g)}
.t{background:var(--c);border:1px solid var(--l);border-radius:10px;overflow-x:auto}table{border-collapse:collapse;width:100%}
th,td{padding:10px 12px;text-align:left;border-bottom:1px solid var(--l);white-space:nowrap}tr:last-child td{border:0}th{font-size:13px;font-weight:600;color:var(--g)}
.n{text-align:right;font-variant-numeric:tabular-nums}.barra{position:relative;width:150px;height:12px;background:var(--l);border-radius:3px}
.barra i,.barra b{position:absolute;left:0;top:0;height:100%;border-radius:3px}.barra i{background:var(--b);opacity:.4}.barra b{background:var(--b)}
.m{padding:2px 8px;border-radius:5px;border:1px solid var(--l);font-size:13px}.m.attiva{color:var(--a);border-color:var(--a)}
</style></head><body><main><h1>$(& $e $titolo)</h1><p>Barra piena: 1% low, i momenti peggiori. Barra chiara: FPS medi. Più sono vicine, più il gioco è fluido.</p>
<div class=t><table><tr><th>Inizio</th><th>Gioco</th><th>Modo</th><th class=n>Minuti</th><th class=n>FPS medi</th><th class=n>1% low</th><th></th><th class=n>Scatti/min</th><th class=n>Video GB</th><th class=n>Watt</th><th class=n>°C</th></tr>$($righe -join "`n")</table></div>
<h2>Serve davvero?</h2><p>1% low (mediana) con gli interventi attivi e in sola osservazione. Per un confronto onesto usa la stessa scena e le stesse impostazioni.</p>
<div class=t><table><tr><th>Gioco</th><th class=n>Con</th><th class=n>Senza</th><th class=n>Differenza</th><th>Esito</th></tr>$($conf -join "`n")</table></div></main></body></html>
"@
    [IO.File]::WriteAllText($html, $pagina, (New-Object Text.UTF8Encoding $true))
    return $html
}
