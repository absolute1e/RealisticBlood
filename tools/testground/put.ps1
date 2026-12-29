# Puts a test build into the folder of mods: put.ps1 -Build K. Only while the game is closed. What was there is moved to tools/portable/installed-..., nothing is deleted.
# -Mods: another folder than that of the game, for checking this script.
param([Parameter(Mandatory = $true)][string]$Build, [string]$Mods = (Join-Path $env:USERPROFILE 'Zomboid\mods'))
$ErrorActionPreference = 'Stop'
$p = 'C:\RealisticBlood\tools\portable'
$from = "$p\build-$Build\RealisticBlood"
$to = "$Mods\RealisticBlood"
if (Get-Process ProjectZomboid64 -ErrorAction SilentlyContinue) { 'GAME IS RUNNING: nothing done.'; exit 2 }
if (-not (Test-Path "$from\42\mod.info")) { "there is no build $Build"; exit 3 }
function Get-Version($folder) { ([regex]::Match([IO.File]::ReadAllText("$folder\42\media\lua\client\RealisticBlood\RB_Core.lua"), 'RB\.VERSION = "([^"]+)"')).Groups[1].Value }
if (Test-Path $to) {
    $was = Get-Version $to
    if ($was -eq (Get-Version $from)) { "installed already: $was"; exit 0 }
    $keep = "$p\installed-$(($was -split ' ')[-1])-$(Get-Date -Format yyyyMMdd_HHmmss)"
    Move-Item $to $keep
    "moved away: $was, to $keep"
}
Copy-Item $from $to -Recurse
$files = @(Get-ChildItem $from -Recurse -File)
$wrong = @($files | Where-Object { $q = $to + $_.FullName.Substring($from.Length); -not (Test-Path $q) -or (Get-FileHash $_.FullName).Hash -ne (Get-FileHash $q).Hash }).Count
"installed: $(Get-Version $to), $($files.Count) files, wrong $wrong"
if ($wrong) { exit 4 }
