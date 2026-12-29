# Starts the game with the test ground and waits until it is built and the zombies stand there. Never closes the game, never starts a second one, opens no other window.
#   launch.ps1            only says what it would do
#   launch.ps1 -Go        does it: installs the test ground, adds it to the list of mods, leaves the mark, starts the game through Steam
#   launch.ps1 -Go -NoBlood    the same with the blood mod taken out of the list of mods (the list as it was is kept in tools/portable/backup)
#   launch.ps1 -Go -Direct     starts the program of the game itself, with the options Steam gives it: Steam asks with a window which way to start, and somebody has to click there
param([switch]$Go, [switch]$NoBlood, [switch]$Direct, [int]$Minutes = 9)
$ErrorActionPreference = 'Stop'
$root = 'C:\RealisticBlood'
$zomboid = Join-Path $env:USERPROFILE 'Zomboid'
$from = "$root\tools\testground\RealisticBloodTest"
$to = "$zomboid\mods\RealisticBloodTest"
$list = "$zomboid\mods\default.txt"
$keep = "$root\tools\portable\backup"
$mark = "$zomboid\mod_storage\realisticbloodtest\autostart.txt"
function Test-Game { [bool](Get-Process ProjectZomboid64 -ErrorAction SilentlyContinue) }

if (Test-Game) { 'GAME IS RUNNING: nothing done. The friend has to close it first.'; exit 2 }
$text = [IO.File]::ReadAllText($list)
$has = $text -match '(?m)^\s*mod\s*=\s*\\?RealisticBloodTest\s*,'
$blood = '(?m)^\s*mod\s*=\s*\\?RealisticBlood\s*,[^\S\r\n]*\r?\n'
if ($NoBlood -and -not $has) { 'The test ground is not in the list of mods, nothing done.'; exit 3 }
if (-not $NoBlood -and $text -notmatch $blood) { 'The blood mod is not in the list of mods, nothing done.'; exit 3 }
"the list of mods has the test ground: $has; installed: $(Test-Path $to)"
if (-not $Go) { 'ready, start with -Go'; exit 0 }

# the friend's list as it was, kept once
New-Item -ItemType Directory -Force $keep | Out-Null
if (-not $has) { Copy-Item $list "$keep\default_$(Get-Date -Format yyyyMMdd_HHmmss).txt" }

# the test ground, the whole folder anew
if (Test-Path $to) { Remove-Item -LiteralPath $to -Recurse -Force -Confirm:$false }
Copy-Item $from $to -Recurse
foreach ($f in Get-ChildItem $from -Recurse -File) {
    if ((Get-FileHash $f.FullName).Hash -ne (Get-FileHash ($to + $f.FullName.Substring($from.Length))).Hash) { "copied wrongly: $($f.Name)"; exit 4 }
}
if (-not $has) {
    $line = [regex]::Match($text, '(?m)^\s*mod\s*=\s*\\?RealisticBlood\s*,[^\S\r\n]*\r?\n').Value
    [IO.File]::WriteAllText($list, $text.Replace($line, $line + ($line -replace 'RealisticBlood', 'RealisticBloodTest')), (New-Object Text.UTF8Encoding($false)))
}

if ($NoBlood -and $text -match $blood) {
    Copy-Item $list "$keep\with_blood_$(Get-Date -Format yyyyMMdd_HHmmss).txt"
    [IO.File]::WriteAllText($list, [regex]::Replace($text, $blood, ''), (New-Object Text.UTF8Encoding($false)))
    'the blood mod was taken out of the list of mods'
}

if (Test-Game) { 'The game was started meanwhile, no mark left.'; exit 2 }
New-Item -ItemType Directory -Force (Split-Path $mark) | Out-Null
[IO.File]::WriteAllText($mark, [string][DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds())
$began = Get-Date
if ($Direct) {
    if (-not (Get-Process steam -ErrorAction SilentlyContinue)) { 'Steam is not running, nothing started.'; Remove-Item -LiteralPath $mark -Confirm:$false; exit 5 }
    $game = 'C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid'
    Start-Process "$game\ProjectZomboid64.exe" -ArgumentList '-agentlib:zbNative', '--' -WorkingDirectory $game
    "started directly at $($began.ToString('HH:mm:ss'))"
} else {
    Start-Process 'steam://rungameid/108600'
    "started through Steam at $($began.ToString('HH:mm:ss'))"
}

# what the game says
$console = "$zomboid\console.txt"
$end = $began.AddMinutes($Minutes)
$seen = @{}
while ((Get-Date) -lt $end) {
    Start-Sleep -Seconds 4
    $game = Get-Process ProjectZomboid64 -ErrorAction SilentlyContinue
    if (-not $game) { if ($seen.game) { 'THE GAME IS GONE'; break } else { continue } }
    if (-not $seen.game) { $seen.game = $true; "game is there after $([int]((Get-Date) - $began).TotalSeconds) s" }
    if (-not (Test-Path $console) -or (Get-Item $console).LastWriteTime -lt $game.StartTime.AddSeconds(5)) { continue }
    try {
        $s = [IO.File]::Open($console, 'Open', 'Read', 'ReadWrite')
        $r = New-Object IO.StreamReader($s)
        $all = $r.ReadToEnd() -split "`r?`n"
        $r.Dispose()
    } catch { continue }
    foreach ($l in $all) { if ($l -match '\[RBTEST\] (.*)$' -and -not $seen[$l]) { $seen[$l] = $true; "[$([int]((Get-Date) - $began).TotalSeconds) s] $($matches[1])" } }
    if ($all -match '\[RBTEST\] (check after 2 s at|SERIES shotgun|FAILED|.*GIVEN UP)') { Start-Sleep -Seconds 3; break }
}
$bad = @($all | Where-Object { $_ -match 'RBT_\w+\.lua|RB_\w+\.lua|attempted index|tried to call' -and $_ -notmatch 'overrides|loading' })
"mark still there: $(Test-Path $mark); lines with Lua errors: $($bad.Count)"
$bad | Select-Object -First 8 | ForEach-Object { $_.Substring(0, [math]::Min(260, $_.Length)) }
if ($all -match '\[RBTEST\] (check after 2 s at \S+ (there 1|there 0, dead already 1)|SERIES shotgun)' -and -not ($all -match '\[RBTEST\] .*(GIVEN UP|FAILED)')) { 'READY' } else { 'NOT READY' }
