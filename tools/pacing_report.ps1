# Prints the character and tradeskill levels a player has as each quest is
# handed in, from the numbers in data/, and which quests they arrive at under
# level (design/progression.md "Pacing check").
#   powershell -ExecutionPolicy Bypass -File tools\pacing_report.ps1 [-Last the_thaw] [-Tune 'progression/character/xp_base=400']
#   -Last: the main story's last quest (everything it requires counts as story)
#   -Tune: data values to try for this run (file/section/key=value)
param([string]$Last = 'the_thaw', [string[]]$Tune = @())
. "$PSScriptRoot\find_godot.ps1"

Push-Location $ProjectRoot
try {
    $flags = @("--last=$Last") + @($Tune | ForEach-Object { "--tune=$_" })
    & $Godot --headless res://tools/pacing_report.tscn -- @flags 2>&1 |
        ForEach-Object { "$_" } | Where-Object { $_ -notmatch '^Godot Engine v' }
} finally { Pop-Location }
