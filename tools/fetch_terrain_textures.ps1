# Downloads the terrain's placeholder textures (CC0, ambientCG, 1K JPG) into
# assets/textures/terrain/ as <layer>_albedo.jpg (the names data/graphics.cfg
# [terrain_textures] expects), then runs Godot's import once.
#   powershell -ExecutionPolicy Bypass -File tools\fetch_terrain_textures.ps1 [-Force]
#   -Force: download again even if the file is already there.
# NOT VERIFIED: written in a container that couldn't reach ambientcg.com, so
# the asset ids and the download URL format (https://ambientcg.com/get?file=
# <AssetId>_1K-JPG.zip) are untested. If one fails, find another on
# https://ambientcg.com/list?q=<word> and change its id below. See
# assets/textures/terrain/SOURCES.md (update it when an id changes).
param([switch]$Force)

# Layer -> ambientCG asset id.
$Assets = [ordered]@{
    grass = 'Grass004'
    dirt  = 'Ground037'
    sand  = 'Ground033'
    mud   = 'Ground049'
    rock  = 'Rock030'
    frost = 'Snow006'
}

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$Target = Join-Path $ProjectRoot 'assets\textures\terrain'
$Temp = Join-Path ([System.IO.Path]::GetTempPath()) 'newer_world_terrain_textures'
New-Item -ItemType Directory -Force -Path $Target, $Temp | Out-Null

$failed = @()
foreach ($layer in $Assets.Keys) {
    $id = $Assets[$layer]
    $out = Join-Path $Target "${layer}_albedo.jpg"
    if ((Test-Path $out) -and -not $Force) {
        Write-Host "$layer : already there ($out), skipped (-Force to replace)"
        continue
    }
    $zip = Join-Path $Temp "${id}_1K-JPG.zip"
    $dir = Join-Path $Temp $id
    $url = "https://ambientcg.com/get?file=${id}_1K-JPG.zip"
    try {
        Write-Host "$layer : downloading $url"
        Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing -Headers @{ 'User-Agent' = 'Mozilla/5.0' }
        if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
        Expand-Archive -Path $zip -DestinationPath $dir -Force
        $color = Get-ChildItem -Path $dir -Recurse -Filter '*_Color.jpg' | Select-Object -First 1
        if (-not $color) { throw "no *_Color.jpg in $zip" }
        Copy-Item $color.FullName $out -Force
        Write-Host "$layer : $($color.Name) -> $out"
    } catch {
        Write-Warning "$layer ($id) failed: $_"
        $failed += $layer
    }
}
Remove-Item -Recurse -Force $Temp -ErrorAction SilentlyContinue

# Import the new files (Godot registers and converts them; the game loads
# them as resources, mipmaps made at load if the import has none).
. "$PSScriptRoot\find_godot.ps1"
if ($failed.Count -gt 0) {
    Write-Warning ("Not fetched: " + ($failed -join ', ') + ". Those layers keep the plain ground colours.")
} else {
    Write-Host "All six fetched. Record them in assets\textures\terrain\SOURCES.md if you changed an id."
}
