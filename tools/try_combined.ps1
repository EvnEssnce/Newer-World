# Tries the combined test version (PRs 14 to 20 and 23 to 26 together) on Ashvale's map: a
# headless server in its own console window and your window, over localhost.
# Close both windows when done.
#   powershell -ExecutionPolicy Bypass -File tools\try_combined.ps1 [-Wings 3] [-Class ranger] [-Tune ...]
# -Wings 3: everyone's wings count as level 3, so you can glide (Drowsmere's
#   course) without a tier 3 Wing Enhancement. Default 0: what you wear decides.
# -Class picks the class the character screen offers first.
# -Tune: data/ values for this run, like run_local_test.ps1.
# Accounts and characters are kept apart from the normal ones
# (user://combined_test.db), so nothing here can change your real characters.
param([string]$Class = 'fighter', [int]$Wings = 0, [string[]]$Tune = @())
. "$PSScriptRoot\find_godot.ps1"
. "$PSScriptRoot\tune_args.ps1"
$tuneArgs = ConvertTo-TuneArgs (@("testing/wings/min_level=$Wings") + $Tune)

Start-Process $Godot -WorkingDirectory $ProjectRoot -ArgumentList (@('--headless', '--', '--server', '--db=user://combined_test.db') + $tuneArgs)
# The server prepares the enemies' paths over the whole map before it answers.
Start-Sleep -Seconds 10
Start-Process $GodotGui -WorkingDirectory $ProjectRoot -ArgumentList (@('--resolution', '1600x900', '--', '--connect', "--class=$Class") + $tuneArgs)
