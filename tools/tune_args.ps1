# Shared by the local run scripts' -Tune parameter: turns each entry into one
# --tune=<file/section/key=value> argument (the same list goes to the server and
# every window, as CLAUDE.md asks). An entry may be pasted with or without its
# leading "--tune=". Start-Process joins arguments with spaces and Godot would
# split one with a space or a quote inside, so those are refused with a message.
# `powershell -File ... -Tune a,b` passes "a,b" as one string, so an entry is also
# split at each comma that starts another file/section/key= (a value's own commas,
# e.g. an array's, stay).
#   . "$PSScriptRoot\tune_args.ps1"; $tuneArgs = ConvertTo-TuneArgs $Tune
function ConvertTo-TuneArgs([string[]]$Tune) {
    $result = @()
    $entries = @()
    foreach ($item in @($Tune)) {
        if ($null -eq $item) { continue }
        $entries += ($item -split ',(?=\s*(?:--tune=)?[^,/=\s]+/[^,/=\s]+/[^,/=\s]+=)')
    }
    foreach ($entry in $entries) {
        if ($null -eq $entry) { continue }
        $value = $entry.Trim()
        if ($value -eq '') { continue }
        if ($value.StartsWith('--tune=')) { $value = $value.Substring(7) }
        if ($value -match '[\s"'']') {
            throw "-Tune '$entry': no spaces or quotes inside one setting (strings need no quotes)."
        }
        if ($value -notmatch '^[^/=]+/[^/=]+/[^/=]+=.*$') {
            throw "-Tune '$entry': expected file/section/key=value, e.g. loot/table_husk/drop_chance=1."
        }
        $result += "--tune=$value"
    }
    return ,$result
}
