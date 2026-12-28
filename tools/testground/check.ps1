# Checks the test ground without the game: makes api.lua from the classes and scripts of the installed game, then runs check.lua.
# The files it makes stay in tools/portable, which is not in the repository.
$ErrorActionPreference = 'Stop'
$root = 'C:\RealisticBlood'
$p = "$root\tools\portable"
$game = 'C:\Program Files (x86)\Steam\steamapps\common\ProjectZomboid'
$out = "$p\testground"
New-Item -ItemType Directory -Force $out | Out-Null
$classes = 'zombie.core.Core', 'zombie.SandboxOptions', 'zombie.SandboxOptions$EnumSandboxOption', 'zombie.iso.weather.ClimateManager', 'zombie.GameTime', 'java.util.ArrayList',
    'zombie.iso.IsoGridSquare', 'zombie.iso.IsoCell', 'zombie.iso.IsoChunk', 'zombie.iso.IsoObject', 'zombie.iso.objects.IsoTree', 'zombie.iso.objects.IsoWindow', 'zombie.iso.objects.IsoThumpable',
    'zombie.iso.objects.IsoDeadBody', 'zombie.characters.IsoPlayer', 'zombie.characters.IsoZombie', 'zombie.inventory.types.HandWeapon', 'zombie.inventory.InventoryItem', 'zombie.inventory.ItemContainer',
    'zombie.vehicles.BaseVehicle', 'zombie.vehicles.VehiclePart',
    # what those inherit from
    'zombie.iso.IsoMovingObject', 'zombie.characters.IsoGameCharacter', 'zombie.characters.IsoLivingCharacter', 'zombie.config.EnumConfigOption', 'zombie.config.IntegerConfigOption', 'zombie.vehicles.VehiclePartOwner', 'zombie.Lua.ModStorage', 'zombie.Lua.LuaManager$GlobalObject$LuaFileWriter', 'java.io.BufferedReader', 'zombie.iso.IsoWorld'
$inherits = @{ IsoPlayer = 'IsoLivingCharacter', 'IsoGameCharacter', 'IsoMovingObject', 'IsoObject'; IsoZombie = 'IsoGameCharacter', 'IsoMovingObject', 'IsoObject'; IsoTree = , 'IsoObject'; IsoWindow = , 'IsoObject'
    IsoThumpable = , 'IsoObject'; IsoDeadBody = 'IsoMovingObject', 'IsoObject'; HandWeapon = , 'InventoryItem'; BaseVehicle = 'IsoMovingObject', 'IsoObject', 'VehiclePartOwner'; EnumSandboxOption = 'EnumConfigOption', 'IntegerConfigOption' }
# method names differ by case (AddItem, addItem), and the tables of PowerShell do not see that by themselves
function New-Table { New-Object Collections.Hashtable ([StringComparer]::Ordinal) }
$made = "$out\classes.lua"
$old = -not (Test-Path $made) -or (Get-Item $made).LastWriteTime -lt (Get-Item "$game\projectzomboid.jar").LastWriteTime -or (Get-Item $made).LastWriteTime -lt (Get-Item $PSCommandPath).LastWriteTime
if ($old) {
$api = New-Table
$now = ''
foreach ($line in & "$p\jdk\bin\javap.exe" -public -cp "$game\projectzomboid.jar" $classes) {
    if ($line -match '^(?:public |final |abstract |sealed |non-sealed )*(?:class|interface) ([\w.$]+)') { $now = $matches[1] -replace '^.*[.$]', ''; $api[$now] = New-Table }
    elseif ($line -match '^\s+public (?:static |final |synchronized |abstract |native |default )*(?:<.*?> )?([\w.$]+)(?:<.*>)?(?:\[\])* (\w+)\((.*)\)') {
        $ret = $matches[1] -replace '^.*[.$]', ''; $name = $matches[2]; $list = $matches[3] -replace '<[^<>]*>', '' -replace '<[^<>]*>', ''
        $n = if ($list.Trim()) { $list.Split(',').Count } else { 0 }
        if (-not $api[$now][$name]) { $api[$now][$name] = New-Table }
        $api[$now][$name][$n] = $ret
    }
}
$s = New-Object Text.StringBuilder
$null = $s.AppendLine('API={}')
foreach ($c in $api.Keys) {
    $all = New-Table
    foreach ($from in @($inherits[$c]) + $c) { if ($from -and $api[$from]) { foreach ($m in $api[$from].Keys) { if (-not $all[$m]) { $all[$m] = New-Table }; foreach ($n in $api[$from][$m].Keys) { $all[$m][$n] = $api[$from][$m][$n] } } } }
    $null = $s.AppendLine("do local t={} API['$c']=t")
    foreach ($m in $all.Keys) { $null = $s.AppendLine("t['$m']={" + (($all[$m].Keys | ForEach-Object { "[$_]='$($all[$m][$_])'" }) -join ',') + '}') }
    $null = $s.AppendLine('end')
}
[IO.File]::WriteAllText($made, $s.ToString())
}
$s = New-Object Text.StringBuilder
$used = [IO.File]::ReadAllText("$root\tools\testground\check.lua")
$lua = (Get-ChildItem "$root\tools\testground\RealisticBloodTest" -Recurse -Filter *.lua | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }) -join "`n"
# events, options, tiles, items, vehicles, outfits: those the mod names and the game has
$events = [IO.File]::ReadAllText("$p\src-42.23\other\zombie\Lua\LuaEventManager.java")
$null = $s.AppendLine('EVENTS={' + (([regex]::Matches($lua, 'Events\.(\w+)') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique | Where-Object { $events.Contains("`"$_`"") } | ForEach-Object { "['$_']=true" }) -join ',') + '}')
$options = [IO.File]::ReadAllText("$p\src-42.23\map\zombie\SandboxOptions.java")
$null = $s.AppendLine('OPTIONS={' + (('DayNightCycle', 'ClimateCycle', 'FogCycle', 'Zombies' | Where-Object { $options.Contains("`"$_`"") } | ForEach-Object { "['$_']=true" }) -join ',') + '}')
$tiles = New-Object Collections.Generic.HashSet[string]
foreach ($l in [IO.File]::ReadLines("$p\tiles.txt")) { $null = $tiles.Add($l.Split('|')[0].Trim()) }
$need = @([regex]::Matches($lua, '"((?:blends|floors|walls|fencing|fixtures|carpentry)_\w+?_\d+)"') | ForEach-Object { $_.Groups[1].Value })
foreach ($i in 0..5) { $need += "blends_grassoverlays_01_$i" }
foreach ($i in 0..2) { $need += "fixtures_stairs_01_$i" }
$null = $s.AppendLine('TILES={' + (($need | Select-Object -Unique | Where-Object { $tiles.Contains($_) } | ForEach-Object { "['$_']=true" }) -join ',') + '}')
$scripts = (Get-ChildItem "$game\media\scripts" -Recurse -Filter *.txt | ForEach-Object { [IO.File]::ReadAllText($_.FullName) }) -join "`n"
$names = @([regex]::Matches($lua, '"Base\.(\w+)"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
$null = $s.AppendLine('ITEMS={' + (($names | Where-Object { $scripts -match "(?m)^\s*item $_\s*$" } | ForEach-Object { "['Base.$_']=true" }) -join ',') + '}')
$null = $s.AppendLine('VEHICLES={' + (($names | Where-Object { $scripts -match "(?m)^\s*vehicle $_\s*$" } | ForEach-Object { "['Base.$_']=true" }) -join ',') + '}')
$clothes = [IO.File]::ReadAllText("$game\media\clothing\clothing.xml")
$null = $s.AppendLine('OUTFITS={' + (('Generic01' | Where-Object { $clothes.Contains("<m_Name>$_</m_Name>") } | ForEach-Object { "['$_']=true" }) -join ',') + '}')
$utf = New-Object Text.UTF8Encoding($false)
[IO.File]::WriteAllText("$out\api.lua", $s.ToString(), $utf)
[IO.File]::WriteAllText("$out\check.lua", $used.Replace('openOut("SITE")', "openOut(`"$($out.Replace('\', '/'))/site.txt`")"), $utf)
# global functions of the game: name and number of arguments
$lm = [IO.File]::ReadAllText("$p\src-42.23\other\zombie\Lua\LuaManager.java")
foreach ($g in @(@('addZombiesInOutfit', 18), @('addVehicleDebug', 4), @('getSprite', 1), @('getMouseX', 0), @('getMouseY', 0), @('instanceof', 2), @('isClient', 0), @('getSandboxOptions', 0), @('getClimateManager', 0), @('getGameTime', 0), @('getPlayer', 0), @('getCell', 0), @('getModStorage', 0), @('getTimestampMs', 0), @('doChallenge', 1), @('createWorld', 1), @('forceChangeState', 1), @('getWorld', 0), @('ZombRand', 1))) {
    $fits = $false
    foreach ($m in [regex]::Matches($lm, "@LuaMethod\(name = `"$($g[0])`", global = true\)\s+public [^(]*\(([^)]*)\)")) { $a = $m.Groups[1].Value -replace '<[^<>]*>', ''; $n = if ($a.Trim()) { $a.Split(',').Count } else { 0 }; if ($n -eq $g[1]) { $fits = $true } }
    if (-not $fits) { "FAIL the game has no $($g[0]) with $($g[1]) arguments" }
}
$ErrorActionPreference = 'Continue'   # what the Lua machine writes about errors is no reason to stop
[Console]::OutputEncoding = $utf
Push-Location "$root\tools\bench"   # stdlib.lua lies there
$first = & "$p\jdk\bin\java.exe" -cp out Host 'C:/RealisticBlood/tools/testground/RealisticBloodTest/42/media/lua/client' "$out/classes.lua" "$out/api.lua" "$out/check.lua" 2>$null | Where-Object { $_ -notmatch '^\s+at |^ERR dumping|^-+$|^STACK TRACE|^se\.krka|^java\.lang' } | Select-Object -First 60 | ForEach-Object { $_.Substring(0, [math]::Min(420, $_.Length)) }
$first
if (-not ($first -match 'all of the test ground|^FAIL')) { 'FAIL the checks of the test ground did not run to the end' }
# the real blood mod with the button that cleans; the parts of the test ground are given by name, so what they require is passed over
[IO.File]::WriteAllText("$out\pass.lua", 'local r=require require=function(m) if string.find(m,"RealisticBloodTest",1,true) then return end return r(m) end', $utf)
$rbt = "$root/tools/testground/RealisticBloodTest/42/media/lua/client/RealisticBloodTest".Replace('\', '/')
& "$p\jdk\bin\java.exe" -cp out Host "$root/42/media/lua/client".Replace('\', '/') mock.lua "$out/pass.lua" "$rbt/RBT_Site.lua" "$rbt/RBT_Test.lua" "$root/tools/testground/clean.lua".Replace('\', '/') 2>$null | Where-Object { $_ -match '^(ok|FAIL|LUA ERROR|  )' } | Select-Object -First 25
Pop-Location
