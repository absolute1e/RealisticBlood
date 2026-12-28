# After the tests: takes the test ground out of the list of mods again. The mod itself and its saves stay; it does nothing in other games.
$ErrorActionPreference = 'Stop'
$zomboid = Join-Path $env:USERPROFILE 'Zomboid'
$list = "$zomboid\mods\default.txt"
if (Get-Process ProjectZomboid64 -ErrorAction SilentlyContinue) { 'GAME IS RUNNING: nothing done.'; exit 2 }
$mark = "$zomboid\mod_storage\realisticbloodtest\autostart.txt"
if (Test-Path $mark) { Remove-Item $mark -Confirm:$false }
# only our line is taken out: the friend may have changed other mods meanwhile
$text = [IO.File]::ReadAllText($list)
$new = [regex]::Replace($text, '(?m)^\s*mod\s*=\s*\\?RealisticBloodTest\s*,[^\S\r\n]*\r?\n', '')
if ($new -ne $text) { [IO.File]::WriteAllText($list, $new, (New-Object Text.UTF8Encoding($false))) }
$copy = Get-ChildItem 'C:\RealisticBlood\tools\portable\backup\default_*.txt' -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -Last 1
function Get-Mods($t) { [regex]::Matches($t, '(?m)^\s*mod\s*=\s*\\?([^,\r\n]+?)\s*,') | ForEach-Object { $_.Groups[1].Value } }
"mods now: $((Get-Mods $new) -join ', ')"
if ($copy) { "the same as before the tests: $(((Get-Mods $new) -join ',') -eq ((Get-Mods ([IO.File]::ReadAllText($copy.FullName))) -join ','))" }
