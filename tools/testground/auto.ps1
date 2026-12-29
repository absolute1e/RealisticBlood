# Measures by itself, one start of the game after the other, with nobody at the computer: auto.ps1 -Runs K,H,NONE,PLAIN,KREC
#   K, H, ...   that build of the blood mod, the whole "Load" (empty wall, shots, bloody wall, clean again)
#   NONE        the blood mod switched off, the empty wall with the control
#   PLAIN       the same without the control
#   ...REC      a build with the recording of pauses.ps1, begun 40 s after the start of the game, long before "Load"
# The test ground does all of it (RBT_Auto.lua, by a file in its storage folder): it goes into the world, ends the pause there and leaves the game by itself. This script puts
# builds in while the game is closed, starts the game, waits and copies the log. It clicks nothing and never closes the game. Each stage has its time; when that is over, or
# Steam asks something with a window, everything stops, the logs so far stay, the game is left as it is, and it says where it stands.
# At the end, whatever the end is, the signs are taken away and the list of mods -List is put back. -Look only says what is in the way of a start.
param([string]$Runs = 'K,H,K,H,NONE,PLAIN,KREC', [int]$Wait = 150, [string]$Name = 'auto', [int]$First = 1, [string]$List = '', [switch]$Look)
$ErrorActionPreference = 'Stop'
$t = 'C:\RealisticBlood\tools\testground'
$logs = 'C:\RealisticBlood\logs'
$steam = 'C:\Program Files (x86)\Steam'
$zomboid = Join-Path $env:USERPROFILE 'Zomboid'
$mods = "$zomboid\mods\default.txt"
$flag = "$zomboid\mod_storage\realisticbloodtest\autoload.txt"
$console = "$zomboid\console.txt"
$utf = New-Object Text.UTF8Encoding($false)
function Get-Game { Get-Process ProjectZomboid64 -ErrorAction SilentlyContinue | Select-Object -First 1 }
function Read-Log { try { $s = [IO.File]::Open($console, 'Open', 'Read', 'ReadWrite'); $r = New-Object IO.StreamReader($s); $a = $r.ReadToEnd(); $r.Dispose(); $a } catch { '' } }
function Say($x) { "$(Get-Date -Format HH:mm:ss) $x" }
# as long as this script runs, the computer does not fall asleep and the screen stays on; no setting of Windows is changed. And whose window is in front is only looked at.
Add-Type -Namespace RB -Name Win -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint f); [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow(); [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr w, out uint p); [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr w);'
function Get-Front { $id = [uint32]0; $null = [RB.Win]::GetWindowThreadProcessId([RB.Win]::GetForegroundWindow(), [ref]$id); $p = Get-Process -Id $id -ErrorAction SilentlyContinue; if ($p) { $p.ProcessName } else { 'nothing' } }
# what Steam waits for in one of its windows, empty when it waits for nothing
function Get-Asking {
    $last = Get-Content "$steam\logs\console_log.txt" -Tail 60 | Where-Object { $_ -match 'AppID 108600, ActionID \d+\] : LaunchApp' } | Select-Object -Last 1
    if ($last -match 'waiting for user response to (\w+)') { $Matches[1] }
}
# what could stop a start
function Get-Trouble {
    if ([IO.File]::ReadAllText("$steam\steamapps\appmanifest_108600.acf") -notmatch '"StateFlags"\s+"4"') { 'Steam wants to update or check the game' }
    $w = "$steam\steamapps\workshop\appworkshop_108600.acf"
    if ((Test-Path $w) -and [IO.File]::ReadAllText($w) -match '"Needs(Update|Download)"\s+"1"') { 'Steam wants to update mods of the workshop' }
    if (-not (Get-Process steam -ErrorAction SilentlyContinue)) { 'Steam is not running' }
    if ((Get-PSDrive C).Free -lt 5GB) { 'less than 5 GB are free on the disk' }
    if (Get-Process LogonUI -ErrorAction SilentlyContinue) { 'the screen of Windows is locked' }
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { 'Windows waits for a restart' }
    if (Get-Game) { 'the game is still running' }
}
$trouble = @(Get-Trouble)
if ($Look) { if ($trouble) { $trouble } else { 'nothing in the way' }; "in front: $(Get-Front)"; exit 0 }
if ($trouble) { "NOT BEGUN: $($trouble -join '; ')"; exit 2 }
$before = [IO.File]::ReadAllText($mods)
if ($before -notmatch '(?m)^\s*mod\s*=\s*\\?RealisticBlood\s*,') { 'The blood mod is not in the list of mods, nothing done.'; exit 3 }
$back = if ($List) { [IO.File]::ReadAllText($List) } else { $before }
$null = [RB.Win]::SetThreadExecutionState(2147483651)

# the stages: what is waited for, the sign in the log that it is over, seconds it may take
$stages = @(
    @('the main menu', '\[RBTEST\] start by itself: opening', 180),
    @('loading of the world', '\[RBTEST\] AUTO goes into the world', 300),
    @('the pause in the world and the building of the ground', '\[RBTEST\] AUTO waits', 120),
    @('the wait before the measuring', '\[RBTEST\] LOAD begins', ($Wait + 40)),
    @('the measuring', '\[RBTEST\] LOAD (done|ended early)', 160),
    @('leaving the game', '\[RBTEST\] AUTO leaves the game', 100),
    @('the end of the process of the game', '$^', 240))

$stuck = ''; $n = $First - 1
try {
    foreach ($run in $Runs.Split(',')) {
        $n++
        $record = $run -match 'REC$'; $build = $run -replace 'REC$'; $bare = $build -in 'NONE', 'PLAIN'
        $file = "$logs\${Name}_${n}_$run.txt"
        Say "RUN $n $run"
        $trouble = @(Get-Trouble)
        if ($trouble) { $stuck = "before the start: $($trouble -join '; ')"; break }
        [IO.File]::WriteAllText($mods, $before, $utf)
        if (-not $bare) {
            powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$t\put.ps1" -Build $build
            if ($LASTEXITCODE) { $stuck = "putting in build $build ($LASTEXITCODE)"; break }
        }
        [IO.Directory]::CreateDirectory((Split-Path $flag)) | Out-Null
        [IO.File]::WriteAllText($flag, ('{0} wait={1} control={2} quit={3}' -f [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds(), $Wait, $(if ($build -eq 'PLAIN') { 'off' } else { 'on' }), $(if ($record) { 60 } else { 2 })))
        $arg = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "$t\launch.ps1", '-Go', '-Minutes', '6')
        if ($bare) { $arg += '-NoBlood' }
        $began = Get-Date
        $launch = Start-Process powershell.exe -ArgumentList $arg -WindowStyle Hidden -PassThru -RedirectStandardOutput "$logs\${Name}_launch.txt"
        $null = $launch.Handle

        # Steam
        $game = $null; $asked = 0
        while (-not $game) {
            Start-Sleep -Seconds 2
            $game = Get-Game
            if ($game) { break }
            $what = Get-Asking
            if ($what) { $asked++ } else { $asked = 0 }
            if ($launch.HasExited -and $launch.ExitCode) { $stuck = "launch.ps1 ($($launch.ExitCode)): $((Get-Content "$logs\${Name}_launch.txt") -join ' ')"; break }
            if ($asked -gt 10) { $stuck = "Steam waits in its window for an answer: $what. Nothing was clicked"; break }
            if (((Get-Date) - $began).TotalSeconds -gt 180) { $stuck = 'Steam: three minutes and no game'; break }
        }
        if ($stuck) { break }
        Say "the game is there, process $($game.Id): $((Get-CimInstance Win32_Process -Filter "ProcessId=$($game.Id)").CommandLine)"

        $at = 0; $since = Get-Date; $recording = $false; $stopped = $false; $front = 0; $looks = 0; $small = 0; $others = @{}; $told = @{}
        while (-not $game.HasExited) {
            Start-Sleep -Seconds 3
            if ($record -and -not $recording -and ((Get-Date) - $game.StartTime).TotalSeconds -gt 40) { $recording = $true; powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$t\pauses.ps1" -Start | Select-Object -Last 1 }
            $log = if ((Get-Item $console).LastWriteTime -gt $game.StartTime) { Read-Log } else { '' }
            foreach ($m in [regex]::Matches($log, '\[RBTEST\] (AUTO (?!stage)[^\r\n]*|LOAD begins[^\r\n]*|LOAD done|LOAD ended early|FAILED[^\r\n]*)')) { if (-not $told[$m.Value]) { $told[$m.Value] = $true; Say $m.Groups[1].Value } }
            while ($at -lt $stages.Count - 1 -and $log -match $stages[$at][1]) { $at++; $since = Get-Date }
            if ($at -eq 4) { $looks++; $who = Get-Front; if ($who -eq 'ProjectZomboid64') { $front++ } else { $others[$who] = 1 }; $game.Refresh(); if ([RB.Win]::IsIconic($game.MainWindowHandle)) { $small++ } }
            if ($recording -and -not $stopped -and $log -match '\[RBTEST\] AUTO end') { $stopped = $true; powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$t\pauses.ps1" -Stop | Set-Content "$logs\${Name}_${n}_pauses.txt" -Encoding utf8; Say "the recording has ended: $([IO.File]::ReadAllText("$logs\pauses_now.txt"))" }
            if (((Get-Date) - $since).TotalSeconds -gt $stages[$at][2] -and -not $game.HasExited) {
                $last = [regex]::Matches($log, '\[RBTEST\] (AUTO [^\r\n]*|LOAD [^|\r\n]*)') | Select-Object -Last 1
                $stuck = "$($stages[$at][0]): more than $($stages[$at][2]) s. Last line: $(if ($last) { $last.Groups[1].Value } else { 'none' }). In front is $(Get-Front). The game is still open and left as it is"
                break
            }
        }
        if (Test-Path $console) { Copy-Item $console $file -Force }
        if ($stuck) { break }
        $log = [IO.File]::ReadAllText($file)
        Say "closed after $([int]((Get-Date) - $began).TotalSeconds) s; in front $front of $looks times$(if ($others.Count) { ' (else: ' + ($others.Keys -join ', ') + ')' }), made small $small; log $file"
        [regex]::Matches($log, '\[RBTEST\] (LOAD [^\r\n]*, ALL \|[^\r\n]*)') | ForEach-Object { '    ' + $_.Groups[1].Value }
        if ($log -notmatch '\[RBTEST\] LOAD done' -or $log -notmatch '\[RBTEST\] AUTO leaves the game') { $stuck = "$($stages[$at][0]): the game closed before its time"; break }
        if ($log -notmatch 'pauses while it measured: 0\b') { $stuck = 'the measuring: the game was in a pause, this run does not count'; break }
        if ($small) { $stuck = 'the measuring: the window of the game was made small, this run does not count'; break }
        if (-not $launch.HasExited) { $null = $launch.WaitForExit(15000) }
        # Windows needs a while to take a process of that size away, half a minute has been seen
        $gone = (Get-Date).AddSeconds(240)
        while ((Get-Game) -and (Get-Date) -lt $gone) { Start-Sleep -Seconds 2 }
        if (Get-Game) { $stuck = 'after leaving: four minutes and the process of the game is still there'; break }
        Start-Sleep -Seconds 10
    }
} finally {
    foreach ($x in $flag, ($flag -replace 'autoload', 'autostart'), ($flag -replace 'autoload', 'autobuild')) { if (Test-Path $x) { Remove-Item -LiteralPath $x -Confirm:$false } }
    [IO.File]::WriteAllText($mods, $back, $utf)
    $null = [RB.Win]::SetThreadExecutionState(2147483648)
}
if ($stuck) { Say "STOPPED at run $n ($run), $stuck"; exit 6 }
Say 'ALL RUNS DONE'
