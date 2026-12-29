# Measures by itself, one start of the game after the other, with nobody at the computer: auto.ps1 -Runs K,H,NONE,PLAIN,KREC
#   K, H, ...   that build of the blood mod, the whole "Load" (empty wall, shots, bloody wall, clean again)
#   NONE        the blood mod switched off, the empty wall with the control
#   PLAIN       the same without the control
#   ...REC      a build with the recording of pauses.ps1, begun 40 s after the start of the game, long before "Load"
# The test ground does all of it (RBT_Auto.lua, by a file in its storage folder), it goes into the world and leaves the game by itself. This script only puts builds in while the
# game is closed, starts the game, waits and copies the log. It never closes the game: when a run takes more than ten minutes, everything stops here and the game is left as it is.
param([string]$Runs = 'K,H,K,H,NONE,PLAIN,KREC', [int]$Wait = 150, [int]$Limit = 10, [string]$Name = 'auto')
$ErrorActionPreference = 'Stop'
$t = 'C:\RealisticBlood\tools\testground'
$logs = 'C:\RealisticBlood\logs'
$zomboid = Join-Path $env:USERPROFILE 'Zomboid'
$list = "$zomboid\mods\default.txt"
$flag = "$zomboid\mod_storage\realisticbloodtest\autoload.txt"
$console = "$zomboid\console.txt"
$utf = New-Object Text.UTF8Encoding($false)
function Get-Game { Get-Process ProjectZomboid64 -ErrorAction SilentlyContinue | Select-Object -First 1 }
function Read-Log {
    try {
        $s = [IO.File]::Open($console, 'Open', 'Read', 'ReadWrite'); $r = New-Object IO.StreamReader($s); $a = $r.ReadToEnd(); $r.Dispose(); $a
    } catch { '' }
}
function Say($x) { "$(Get-Date -Format HH:mm:ss) $x" }

# as long as this script runs, the computer does not fall asleep and the screen stays on; no setting of Windows is changed. And whose window is in front is only looked at.
Add-Type -Namespace RB -Name Win -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint f); [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow(); [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr w, out uint p);'
$null = [RB.Win]::SetThreadExecutionState(2147483651)
function Test-Front($game) { $id = [uint32]0; $null = [RB.Win]::GetWindowThreadProcessId([RB.Win]::GetForegroundWindow(), [ref]$id); $id -eq $game.Id }

if (Get-Game) { 'GAME IS RUNNING: nothing done.'; exit 2 }
$before = [IO.File]::ReadAllText($list)
if ($before -notmatch '(?m)^\s*mod\s*=\s*\\?RealisticBlood\s*,') { 'The blood mod is not in the list of mods, nothing done.'; exit 3 }
$n = 0
foreach ($run in $Runs.Split(',')) {
    $n++
    $record = $run -match 'REC$'
    $build = $run -replace 'REC$'
    $bare = $build -in 'NONE', 'PLAIN'
    $file = "$logs\${Name}_${n}_$run.txt"
    Say "RUN $n $run"
    if (Get-Game) { 'GAME IS RUNNING: stopped.'; exit 2 }
    [IO.File]::WriteAllText($list, $before, $utf)
    if (-not $bare) {
        powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$t\put.ps1" -Build $build
        if ($LASTEXITCODE) { "put.ps1 said no ($LASTEXITCODE): stopped."; exit 4 }
    }
    [IO.Directory]::CreateDirectory((Split-Path $flag)) | Out-Null
    [IO.File]::WriteAllText($flag, ('{0} wait={1} control={2} quit={3}' -f [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds(), $Wait, $(if ($build -eq 'PLAIN') { 'off' } else { 'on' }), $(if ($record) { 60 } else { 2 })))
    $arg = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "$t\launch.ps1", '-Go', '-Minutes', "$Limit")
    if ($bare) { $arg += '-NoBlood' }
    $end = (Get-Date).AddMinutes($Limit)
    $began = Get-Date
    $launch = Start-Process powershell.exe -ArgumentList $arg -WindowStyle Hidden -PassThru -RedirectStandardOutput "$logs\${Name}_launch.txt"
    $null = $launch.Handle
    $seen = $false; $recording = $false; $stopped = $false; $front = 0; $looks = 0; $told = @{}
    while ($true) {
        Start-Sleep -Seconds 3
        $game = Get-Game
        if (-not $game) {
            if ($seen) { break }
            if ($launch.HasExited -and $launch.ExitCode) { Get-Content "$logs\${Name}_launch.txt"; "launch.ps1 said no ($($launch.ExitCode)): stopped."; exit 5 }
        } else {
            if (-not $seen) { $seen = $true; Say "the game is there, process $($game.Id)" }
            if ($record -and -not $recording -and ((Get-Date) - $game.StartTime).TotalSeconds -gt 40) { $recording = $true; powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$t\pauses.ps1" -Start | Select-Object -Last 1 }
            if ((Get-Item $console).LastWriteTime -gt $game.StartTime) {
                $log = Read-Log
                foreach ($m in [regex]::Matches($log, '\[RBTEST\] (AUTO [^\r\n]*|LOAD begins[^\r\n]*|LOAD done|LOAD ended early|FAILED[^\r\n]*)')) { if (-not $told[$m.Value]) { $told[$m.Value] = $true; Say $m.Groups[1].Value } }
                if ($log -match '\[RBTEST\] LOAD begins' -and $log -notmatch '\[RBTEST\] LOAD (done|ended early)') { $looks++; if (Test-Front $game) { $front++ } }
                if ($recording -and -not $stopped -and $log -match '\[RBTEST\] AUTO end') { $stopped = $true; powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$t\pauses.ps1" -Stop | Set-Content "$logs\${Name}_${n}_pauses.txt" -Encoding utf8; Say "the recording has ended: $([IO.File]::ReadAllText("$logs\pauses_now.txt"))" }
            }
        }
        if ((Get-Date) -gt $end) {
            if (Test-Path $console) { Copy-Item $console $file -Force }
            Say "STOPPED: after $Limit minutes the game $(if ($game) { 'is still open' } elseif ($seen) { 'is closed' } else { 'has not begun' }). It is left as it is. The log so far: $file"
            exit 6
        }
    }
    Copy-Item $console $file -Force
    $log = [IO.File]::ReadAllText($file)
    Say "closed after $([int]((Get-Date) - $began).TotalSeconds) s; the window was in front $front of $looks times; log $file"
    [regex]::Matches($log, '\[RBTEST\] (LOAD [^\r\n]*, ALL \|[^\r\n]*)') | ForEach-Object { '    ' + $_.Groups[1].Value }
    if ($log -notmatch '\[RBTEST\] LOAD done' -or $log -notmatch '\[RBTEST\] AUTO leaves the game') { Say 'STOPPED: this run did not go to its end.'; exit 7 }
    if (-not $launch.HasExited) { $null = $launch.WaitForExit(15000) }
    Start-Sleep -Seconds 10
}
[IO.File]::WriteAllText($list, $before, $utf)
if (Test-Path $flag) { Remove-Item -LiteralPath $flag -Confirm:$false }
$null = [RB.Win]::SetThreadExecutionState(2147483648)
Say 'ALL RUNS DONE'
