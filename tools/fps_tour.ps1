# How fast the world map draws on this computer: stands a camera at eight
# fixed spots in Ashvale and Coldmarch and lists the frames per second, the
# graphics card's time and what was drawn (tools/fps_tour.gd). No server, no
# login. A small window that can't take focus shows up meanwhile; the picture
# itself is drawn off screen at -Size. Close other games first.
#   powershell -ExecutionPolicy Bypass -File tools\fps_tour.ps1 [-Preset high] [-Size 2560x1440] [-Seconds 2] [-Spots town_plaza,west_forest] [-Detail] [-Shots shots] [-Compare] [-Tune 'graphics/ground/cell_size=0']
# -Compare runs it twice: first as Ashvale was drawn before 2026-12-24 (the
#   ground in one piece, every tree throwing the shadow of its full model),
#   then as it is now.
# -Detail measures each spot again with one part of the world hidden at a
#   time (trees, grass, houses, shadows...): the difference is what it costs.
# -Shots saves a picture per spot in that folder (relative to the project).
# The results also land in build\fps_tour\<before|now>.log.
param(
    [ValidateSet('low', 'medium', 'high')][string]$Preset = 'high',
    [string]$Size = '1920x1080',
    [double]$Seconds = 2,
    [string[]]$Spots = @(),
    [switch]$Detail,
    [string]$Shots = '',
    [switch]$Compare,
    [string[]]$Tune = @()
)
. "$PSScriptRoot\find_godot.ps1"
. "$PSScriptRoot\tune_args.ps1"

$before = @('graphics/ground/cell_size=0', 'graphics/decor/tree_shadow_cell_size=0')
$override = Join-Path $ProjectRoot 'override.cfg'
if (Test-Path $override) { throw "override.cfg already exists in $ProjectRoot; not touching it." }
$logDir = Join-Path $ProjectRoot 'build\fps_tour'
New-Item -ItemType Directory -Force $logDir | Out-Null

function Invoke-Tour([string]$Name, [string[]]$Settings) {
    $log = Join-Path $logDir "$Name.log"
    $seconds = $Seconds.ToString([Globalization.CultureInfo]::InvariantCulture)
    $tourArgs = @('--path', '.', '--resolution', '320x180', 'res://tools/fps_tour.tscn', '--',
        "--preset=$Preset", "--size=$Size", "--seconds=$seconds")
    if ($Spots) { $tourArgs += "--spots=$($Spots -join ',')" }
    if ($Detail) { $tourArgs += '--detail' }
    if ($Shots) {
        $dir = Join-Path $Shots $Name
        New-Item -ItemType Directory -Force (Join-Path $ProjectRoot $dir) | Out-Null
        $tourArgs += "--shots=$($dir -replace '\\', '/')"
    }
    $tourArgs += ConvertTo-TuneArgs $Settings
    [IO.File]::WriteAllText($override, "[display]`n`nwindow/size/no_focus=true`n")
    try {
        $tour = Start-Process $GodotGui -WorkingDirectory $ProjectRoot -PassThru -ArgumentList $tourArgs `
            -RedirectStandardOutput $log -RedirectStandardError (Join-Path $logDir "$Name.err.log")
        Start-Sleep -Seconds 3
    } finally {
        Remove-Item $override -ErrorAction SilentlyContinue
    }
    $tour | Wait-Process -Timeout 900 -ErrorAction SilentlyContinue
    if (-not $tour.HasExited) { Stop-Process -Id $tour.Id -Force }
    ''
    "$($Name): $log"
    Get-Content $log | Where-Object { $_ -like 'TOUR*' }
}

if ($Compare) { Invoke-Tour 'before' ($before + $Tune) }
Invoke-Tour 'now' $Tune
