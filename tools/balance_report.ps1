# Prints what every weapon and class does in a fight, worked out from the
# numbers in data/: damage a second alone, in a pack and from afar, healing, and
# how much a guard holds. Run it before and after changing weapon, ability or
# mastery numbers. Takes about a minute.
#   powershell -ExecutionPolicy Bypass -File tools\balance_report.ps1 [-Class ranger] [-Weapon longbow] [-Tune 'weapon_longbow/heavy/damage=150']
#   -Class: only this class's weapons
#   -Weapon: only this one, with what each of its abilities adds
#   -Tune: data values to try for this run (file/section/key=value)
param([string]$Class = '', [string]$Weapon = '', [string[]]$Tune = @())
. "$PSScriptRoot\find_godot.ps1"

Push-Location $ProjectRoot
try {
    $flags = @($Tune | ForEach-Object { "--tune=$_" })
    if ($Class) { $flags += "--class=$Class" }
    if ($Weapon) { $flags += "--only=$Weapon" }
    & $Godot --headless res://tools/balance_report.tscn -- @flags 2>&1 |
        ForEach-Object { "$_" } | Where-Object { $_ -notmatch '^Godot Engine v' }
} finally { Pop-Location }
