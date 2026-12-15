# Downloads the models' placeholder textures (G1e: CC0, ambientCG, 1K JPG) into
# assets/textures/models/ as <slot>_albedo.jpg (the names data/graphics.cfg
# [model_textures] expects), then runs Godot's import once.
#   powershell -ExecutionPolicy Bypass -File tools\fetch_model_textures.ps1 [-Force]
#   -Force: download again even if the file is already there.
# NOT VERIFIED: written in a container that couldn't reach ambientcg.com, so
# the asset ids and the download URL format (https://ambientcg.com/get?file=
# <AssetId>_1K-JPG.zip) are untested. If one fails, find another on
# https://ambientcg.com/list?q=<word> and change its id below. See
# assets/textures/models/SOURCES.md (update it when an id changes).
param([switch]$Force)

# Slot -> ambientCG asset id.
$Assets = [ordered]@{
    bark     = 'Bark007'
    leaves   = 'Moss002'
    stone    = 'Rock023'
    wood     = 'Planks021'
    plaster  = 'Plaster001'
    shingles = 'RoofingTiles006'
    metal    = 'Metal032'
}

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$Target = Join-Path $ProjectRoot 'assets\textures\models'
$Temp = Join-Path ([System.IO.Path]::GetTempPath()) 'newer_world_model_textures'
New-Item -ItemType Directory -Force -Path $Target, $Temp | Out-Null

$failed = @()
foreach ($slot in $Assets.Keys) {
    $id = $Assets[$slot]
    $out = Join-Path $Target "${slot}_albedo.jpg"
    if ((Test-Path $out) -and -not $Force) {
        Write-Host "$slot : already there ($out), skipped (-Force to replace)"
        continue
    }
    $zip = Join-Path $Temp "${id}_1K-JPG.zip"
    $dir = Join-Path $Temp $id
    $url = "https://ambientcg.com/get?file=${id}_1K-JPG.zip"
    try {
        Write-Host "$slot : downloading $url"
        Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing -Headers @{ 'User-Agent' = 'Mozilla/5.0' }
        if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
        Expand-Archive -Path $zip -DestinationPath $dir -Force
        $color = Get-ChildItem -Path $dir -Recurse -Filter '*_Color.jpg' | Select-Object -First 1
        if (-not $color) { throw "no *_Color.jpg in $zip" }
        Copy-Item $color.FullName $out -Force
        Write-Host "$slot : $($color.Name) -> $out"
    } catch {
        Write-Warning "$slot ($id) failed: $_"
        $failed += $slot
    }
}
Remove-Item -Recurse -Force $Temp -ErrorAction SilentlyContinue

# Import the new files (Godot registers and converts them; the game loads
# them as resources, mipmaps made at load if the import has none).
. "$PSScriptRoot\find_godot.ps1"
if ($failed.Count -gt 0) {
    Write-Warning ("Not fetched: " + ($failed -join ', ') + ". Those slots keep the plain model colours.")
} else {
    Write-Host "All seven fetched. Record them in assets\textures\models\SOURCES.md if you changed an id."
}
