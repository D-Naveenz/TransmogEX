#Requires -Version 7.0
[CmdletBinding()]
param([Parameter(Mandatory)] [string] $GameRoot)

$ErrorActionPreference = 'Stop'
$game = (Resolve-Path -LiteralPath $GameRoot).Path
$equipment = Join-Path $game 'r6/scripts/EquipmentEx'
$stockHashes = [ordered]@{
    'EquipmentEx.reds' = 'CE00AC4005E29034F99D9EFF005028422348BE4FF17354F2D9FDE1D86006FFD6'
    'EquipmentEx.Global.reds' = 'A072DB36761375077285F5635599C9FF118AC3B1E0125144015CBCAE261DC620'
}

$backups = foreach ($name in $stockHashes.Keys) {
    $source = Join-Path $equipment $name
    $target = [IO.Path]::ChangeExtension($source, '.transmogex-stock.bak')
    $bytes = [IO.File]::ReadAllBytes($source)
    $digest = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes))
    if ($digest -cne $stockHashes[$name]) {
        throw "Expected the stock Equipment-EX 1.3.3 script at $source."
    }
    $exists = Test-Path -LiteralPath $target
    if ($exists -and (!(Test-Path -LiteralPath $target -PathType Leaf) -or
        (Get-FileHash -LiteralPath $target).Hash -cne $digest)) {
        throw "Existing backup differs from stock: $target"
    }
    @{ Path = $target; Bytes = $bytes; Exists = $exists }
}

$created = [Collections.Generic.List[string]]::new()
try {
    foreach ($backup in $backups) {
        if ($backup.Exists) { continue }
        $stream = [IO.File]::Open($backup.Path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
        try {
            $created.Add($backup.Path)
            $stream.Write($backup.Bytes, 0, $backup.Bytes.Length)
        } finally {
            $stream.Dispose()
        }
    }
} catch {
    foreach ($path in $created) { Remove-Item -LiteralPath $path }
    throw
}

$backups | ForEach-Object { $_.Path }
