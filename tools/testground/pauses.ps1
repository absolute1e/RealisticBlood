# Asks the running game from outside what its Java does: garbage collection, stops of all threads, code that is compiled anew, and what the main thread was at. Uses jcmd of the
# portable JDK. No file of the game is changed, nothing is installed, the game is neither started nor closed; when it ends, the recording ends with it.
#   pauses.ps1 -Start           begins, a second or two (the game may be in the main menu or in a game)
#   pauses.ps1 -Stop            ends it and says what was longest
#   pauses.ps1 -Read FILE.jfr   only says what is in a recording
#   -Id N                       another Java process than the game, for checking this script
param([switch]$Start, [switch]$Stop, [string]$Read, [int]$Id, [int]$Longer = 15)
$ErrorActionPreference = 'Stop'
$jdk = 'C:\RealisticBlood\tools\portable\jdk\bin'
$logs = 'C:\RealisticBlood\logs'
$note = "$logs\pauses_now.txt"
[Threading.Thread]::CurrentThread.CurrentCulture = [Globalization.CultureInfo]::InvariantCulture

function Show-Recording($file) {
    $ErrorActionPreference = 'Continue'
    "recording $file, $([int]((Get-Item $file).Length / 1KB)) KB"
    $names = 'jdk.GarbageCollection,jdk.GCPhasePause,jdk.ZAllocationStall,jdk.ZRelocationSetGroup,jdk.SafepointBegin,jdk.ExecuteVMOperation,jdk.Compilation,jdk.Deoptimization,jdk.CodeCacheFull,jdk.JavaMonitorEnter,jdk.ThreadPark,jdk.FileRead,jdk.FileWrite'
    $now = ''; $got = @{}; $long = New-Object Collections.ArrayList; $at = ''; $ms = 0.0; $what = ''
    foreach ($l in & "$jdk\jfr.exe" print --events $names --stack-depth 1 $file) {
        if ($l -match '^(jdk\.\w+) \{') { $now = $Matches[1]; $got[$now] = 1 + $got[$now]; $ms = 0.0; $what = ''; $at = '' }
        elseif ($l -match '^\s+startTime = (\S+)') { $at = $Matches[1] }
        elseif ($l -match '^\s+(?:duration|sumOfPauses) = ([\d.]+) (us|ms|s)\b') { $v = [double]$Matches[1] * @{ us = 0.001; ms = 1; s = 1000 }[$Matches[2]]; if ($v -gt $ms) { $ms = $v } }
        elseif ($l -match '^\s+(?:method|operation|name|cause|eventThread|reason|path) = (.+)$') { $what += ' ' + $Matches[1].Trim() }
        elseif ($l -eq '}' -and $ms -ge $Longer) { $null = $long.Add([pscustomobject]@{ ms = $ms; at = $at; event = $now; what = $what }) }
    }
    'events: ' + (($got.Keys | Sort-Object | ForEach-Object { "$($_ -replace '^jdk\.') $($got[$_])" }) -join ', ')
    "longer than $Longer ms (compiling and waiting threads are only harmful if it is the main thread or all of them):"
    $long | Where-Object { $_.event -notin 'jdk.ThreadPark' } | Sort-Object ms -Descending | Select-Object -First 25 | ForEach-Object { "  $($_.at) $([Math]::Round($_.ms, 1)) ms $($_.event -replace '^jdk\.')$($_.what.Substring(0, [Math]::Min(150, $_.what.Length)))" }
}

if ($Read) { Show-Recording $Read; exit 0 }
if (-not ($Start -or $Stop)) { 'say -Start, -Stop or -Read FILE'; exit 1 }
if (-not $Id) {
    $game = Get-Process ProjectZomboid64 -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $game) { 'THE GAME IS NOT RUNNING: nothing done.'; exit 2 }
    $Id = $game.Id
}
if ($Start) {
    $name = "pauses_$(Get-Date -Format yyyyMMdd_HHmmss)"
    & "$jdk\jcmd.exe" $Id JFR.start name=blood settings=profile maxsize=300m filename="$logs\$name.jfr"
    & "$jdk\jcmd.exe" $Id VM.log output="$logs\$name.log" "what=gc*=info,safepoint*=info,deoptimization*=debug,codecache*=info,jit+compilation=debug" decorators=utctime,uptime
    if ($LASTEXITCODE) { "jcmd said no ($LASTEXITCODE)"; exit 3 }
    & "$jdk\jcmd.exe" $Id Compiler.codecache | Set-Content "$logs\$name.codecache.txt" -Encoding utf8
    [IO.File]::WriteAllText($note, "$Id $name")
    "RECORDING process $Id to $logs\$name.jfr and .log"
} else {
    if (-not (Test-Path $note)) { 'nothing was started'; exit 4 }
    $old, $name = [IO.File]::ReadAllText($note).Trim() -split ' '
    if ($old -ne "$Id") { "the recording belongs to process $old, this is $Id" ; exit 5 }
    & "$jdk\jcmd.exe" $Id Compiler.codecache | Add-Content "$logs\$name.codecache.txt" -Encoding utf8
    Get-Content "$logs\$name.codecache.txt" | Where-Object { $_ -match 'size=|used=|full_count|stopped_count|restarted_count|compilation' }
    & "$jdk\jcmd.exe" $Id JFR.stop name=blood | Select-Object -Last 1
    & "$jdk\jcmd.exe" $Id VM.log output="$logs\$name.log" what=all=off | Out-Null
    Show-Recording "$logs\$name.jfr"
    $stops = @(Select-String "$logs\$name.log" -Pattern 'Total:\s*(\d+) ns' | ForEach-Object { [double]$_.Matches[0].Groups[1].Value / 1e6 })
    if ($stops.Count) { "stops of all threads: $($stops.Count), longest $([Math]::Round(($stops | Measure-Object -Maximum).Maximum, 2)) ms" }
}
