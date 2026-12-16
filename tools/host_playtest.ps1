# Hosts a playtest with other people on this PC: a dedicated server in its own
# console window (close it to stop the server) and your game window connected to
# it. Friends connect to this PC's Tailscale address (printed below). See
# HOSTING.md.
#   powershell -ExecutionPolicy Bypass -File tools\host_playtest.ps1 [-Class mage] [-NoClassChange]
# -NoClassChange turns off the K panel's Class picker (a test tool) for everyone:
# the server's data\*.cfg values are what every player gets.
# -Tune overrides data/ values for this run, one file/section/key=value per entry
# (e.g. -Tune 'loot/table_husk/drop_chance=1'); the server sends its values to
# every player as they connect, friends included.
param([string]$Class = 'fighter', [switch]$NoClassChange, [int]$Port = 0, [string[]]$Tune = @())
. "$PSScriptRoot\find_godot.ps1"
. "$PSScriptRoot\tune_args.ps1"
$tuneArgs = ConvertTo-TuneArgs $Tune

$serverArgs = @('--headless', '--', '--server')
if ($Port) { $serverArgs += "--port=$Port" }
if ($NoClassChange) { $serverArgs += '--tune=testing/class_change/enabled=false' }
$serverArgs += $tuneArgs
Start-Process $Godot -WorkingDirectory $ProjectRoot -ArgumentList $serverArgs
Start-Sleep -Seconds 2

$address = if ($Port) { "127.0.0.1:$Port" } else { '127.0.0.1' }
Start-Process $GodotGui -WorkingDirectory $ProjectRoot -ArgumentList (@('--', '--connect', "--address=$address", "--class=$Class") + $tuneArgs)

$tailscale = Get-Command tailscale -ErrorAction SilentlyContinue
if (-not $tailscale -and (Test-Path "$env:ProgramFiles\Tailscale\tailscale.exe")) {
    $tailscale = "$env:ProgramFiles\Tailscale\tailscale.exe"
}
$portText = if ($Port) { ":$Port" } else { '' }
if ($tailscale) {
    $ip = (& $tailscale ip -4 2>$null | Select-Object -First 1)
    if ($ip) { "Friends connect to: $ip$portText" } else { "Tailscale isn't connected: sign in to Tailscale first." }
} else {
    "Tailscale isn't installed (see HOSTING.md). On your own network, friends can use this PC's LAN address."
}
