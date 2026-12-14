# Exports the dedicated server for Linux x86_64 (the "Dedicated Server" preset:
# textures and meshes stripped, data\*.cfg packed inside) to
# build\export_server\NewerWorldServer.x86_64 with the godot-sqlite .so and a copy
# of data\*.cfg (build\export_server\data) beside it, and packs them as
# build\export_server\NewerWorldServer.tar.gz for a rented Linux machine. See HOSTING.md, "Rented server". On Linux or a Mac:
# tools/export_server.sh does the same.
#   powershell -ExecutionPolicy Bypass -File tools\export_server.ps1
# Needs Godot's export templates once (the same download as export_client.ps1:
# Editor > Manage Export Templates > Download and Install).
# Re-export after every code change: clients must run the same code as the
# server. Tuning edits don't need one: the server reads the data folder beside
# it first (edit those files on the machine and restart it).
. "$PSScriptRoot\find_godot.ps1"

if ((Split-Path $Godot -Leaf) -notmatch '^Godot_v([\d.]+)-([a-z]+)_') {
    throw "Can't tell Godot's version from $Godot."
}
$templateVersion = "$($Matches[1]).$($Matches[2])"
$templates = Join-Path $env:APPDATA "Godot\export_templates\$templateVersion"
if (-not (Test-Path (Join-Path $templates 'linux_release.x86_64'))) {
    throw "Godot's Linux export templates for $templateVersion aren't installed ($templates). In the Godot editor: Editor > Manage Export Templates > Download and Install."
}

$outDir = Join-Path $ProjectRoot 'build\export_server'
New-Item -ItemType Directory -Force $outDir | Out-Null
$bin = Join-Path $outDir 'NewerWorldServer.x86_64'
Remove-Item $bin, (Join-Path $outDir '*.so'), (Join-Path $outDir 'NewerWorldServer.tar.gz') -ErrorAction SilentlyContinue
Remove-Item (Join-Path $outDir 'data') -Recurse -ErrorAction SilentlyContinue
# The code version (CodeVersion), packed in as code_version.txt: the server
# refuses clients on other code (see export_client.ps1).
$stamp = Join-Path $ProjectRoot 'code_version.txt'
try {
    Start-Process $Godot -WorkingDirectory $ProjectRoot -WindowStyle Hidden -Wait `
        -ArgumentList '--headless', '--script', 'res://tools/write_code_version.gd' `
        -RedirectStandardOutput (Join-Path $outDir 'version.log') `
        -RedirectStandardError (Join-Path $outDir 'version.err.log')
    if (-not (Test-Path $stamp)) {
        Get-Content (Join-Path $outDir 'version.log'), (Join-Path $outDir 'version.err.log') | Select-Object -Last 20
        throw "Couldn't write the code version (logs in build\export_server)."
    }
    $version = (Get-Content $stamp -Raw).Trim()
    Start-Process $Godot -WorkingDirectory $ProjectRoot -WindowStyle Hidden -Wait `
        -ArgumentList '--headless', '--export-release', '"Dedicated Server"', '"build/export_server/NewerWorldServer.x86_64"' `
        -RedirectStandardOutput (Join-Path $outDir 'export.log') `
        -RedirectStandardError (Join-Path $outDir 'export.err.log')
} finally {
    Remove-Item $stamp -ErrorAction SilentlyContinue
}
if (-not (Test-Path $bin)) {
    Get-Content (Join-Path $outDir 'export.log'), (Join-Path $outDir 'export.err.log') | Select-Object -Last 20
    throw "Export failed (logs in build\export_server)."
}
# The godot-sqlite .so is exported beside the binary; the server can't open its
# database without it.
$libs = @(Get-ChildItem $outDir -Filter '*.so' | Select-Object -ExpandProperty Name)
if ($libs.Count -eq 0) {
    throw "The godot-sqlite library wasn't exported beside the server."
}
# The tuning beside the binary (Tuning reads data/ next to an exported server,
# falling back to the packed copy file by file).
$dataOut = Join-Path $outDir 'data'
New-Item -ItemType Directory -Force $dataOut | Out-Null
Copy-Item (Join-Path $ProjectRoot 'data\*.cfg') $dataOut
# tar.exe ships with Windows 10 and later. Files from Windows lose their
# executable bit: HOSTING.md's steps chmod the binary after unpacking.
Push-Location $outDir
try {
    tar.exe -czf NewerWorldServer.tar.gz NewerWorldServer.x86_64 @libs data
} finally {
    Pop-Location
}
"Exported $bin (code version $version)"
"Copy $(Join-Path $outDir 'NewerWorldServer.tar.gz') to the server (HOSTING.md, `"Rented server`")."
