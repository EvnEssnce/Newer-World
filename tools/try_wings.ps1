# Tries the level 3 glide and the Ashwing Matriarch's wing gates on a small map
# of their own (game/maps/wing_trial.tscn): a headless server in its own console
# window and your window, over localhost. Everyone's wings count as level 3 and
# every mastery point is given. Close both windows when done.
#   powershell -ExecutionPolicy Bypass -File tools\try_wings.ps1 [-Class ranger] [-Level 2] [-Full]
# -Class picks the class the character screen offers first (any of the six).
# -Level: the wing level everyone has at least (2 = what's missing without Kindled wings).
# -Full: the Matriarch's real health and damage. Without it she is much weaker, so
#        a new character with no gear can see the whole fight alone.
# Accounts and characters are kept apart from the normal ones (user://wing_trial.db).
# On a Mac or Linux: sh tools/run_local_mac.sh with the same --tune= values.
param([string]$Class = 'fighter', [int]$Level = 3, [switch]$Full)
. "$PSScriptRoot\find_godot.ps1"
. "$PSScriptRoot\tune_args.ps1"
$tune = @('world/map/id=wing_trial', "testing/wings/min_level=$Level", 'testing/progression/full_points=true')
if (-not $Full) {
    $tune += @('enemy_ashwing_matriarch/stats/max_health=3000', 'enemy_ashwing_matriarch/attack/damage=120',
        'zones/zone_ashfall/damage=60')
}
$tuneArgs = ConvertTo-TuneArgs $tune

Start-Process $Godot -WorkingDirectory $ProjectRoot -ArgumentList (@('--headless', '--', '--server', '--db=user://wing_trial.db') + $tuneArgs)
Start-Sleep -Seconds 1
Start-Process $GodotGui -WorkingDirectory $ProjectRoot -ArgumentList (@('--resolution', '1600x900', '--', '--connect', "--class=$Class") + $tuneArgs)
