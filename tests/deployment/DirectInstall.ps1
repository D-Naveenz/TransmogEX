#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Package,
    [Parameter(Mandatory)] [string] $StockEquipmentEx,
    [string] $Stage
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$fixture = Join-Path $repo "out/direct-install-test-$([guid]::NewGuid().ToString('N'))"
$game = Join-Path $fixture 'game'
$expanded = Join-Path $fixture 'expanded'
$equipment = Join-Path $game 'r6/scripts/EquipmentEx'
$backupCommand = Join-Path $repo 'scripts/Backup-EquipmentEx.ps1'
$stock = (Resolve-Path -LiteralPath $StockEquipmentEx).Path
$scripts = 'EquipmentEx.reds', 'EquipmentEx.Global.reds'

function Assert-BackupFails([string] $Pattern) {
    try {
        & $backupCommand -GameRoot $game | Out-Null
    } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw }
        return
    }
    throw 'The backup command accepted an invalid fixture.'
}

$archive = Get-Item -LiteralPath $Package
$hash = (Get-FileHash -LiteralPath $archive.FullName).Hash.ToLowerInvariant()
$sidecar = Join-Path $archive.DirectoryName ($archive.BaseName + '.sha256')
if ((Get-Content -LiteralPath $sidecar -Raw).TrimEnd() -cne "$hash  $($archive.Name)") {
    throw 'Package checksum mismatch.'
}
Expand-Archive -LiteralPath $archive.FullName -DestinationPath $expanded
foreach ($unexpected in 'game', 'compatibility', 'docs', 'scripts', 'VERSION.txt') {
    if (Test-Path -LiteralPath (Join-Path $expanded $unexpected)) { throw "Unexpected archive entry: $unexpected" }
}
if (Get-ChildItem -LiteralPath $expanded -File -Recurse | Where-Object Extension -In '.ps1', '.bak') {
    throw 'The archive contains a deployment script or backup.'
}
$plugin = Join-Path $expanded 'red4ext/plugins/TransmogEX'
foreach ($name in 'TransmogEX', 'ImmersiveWashroom') {
    foreach ($relative in "archive/pc/mod/$name.archive", "red4ext/plugins/$name/$name.dll") {
        $file = Get-Item -LiteralPath (Join-Path $expanded $relative)
        if (!$file.Length) { throw "Empty package entry: $relative" }
        if ($Stage -and (Get-FileHash -LiteralPath $file.FullName).Hash -cne
            (Get-FileHash -LiteralPath (Join-Path $Stage $relative)).Hash) {
            throw "Packaged file differs from the built stage: $relative"
        }
    }
}
foreach ($mapping in @(
    @{ Source = 'reds/TransmogEX/PresetMigration/PresetMigration.reds'; Target = 'Scripts/PresetMigration/PresetMigration.reds' }
    @{ Source = 'compatibility/EquipmentEx/LICENSE'; Target = 'licenses/EquipmentEx-LICENSE.txt' }
)) {
    $source = Join-Path $repo $mapping.Source
    $destination = Join-Path $plugin $mapping.Target
    if ((Get-FileHash -LiteralPath $destination).Hash -cne (Get-FileHash -LiteralPath $source).Hash) {
        throw "Packaged file differs from its source: $destination"
    }
}

New-Item -ItemType Directory -Path $equipment -Force | Out-Null
foreach ($name in $scripts + @('EquipmentEx.Localization.reds', 'LICENSE')) {
    Copy-Item -LiteralPath (Join-Path $stock $name) -Destination $equipment
}
$original = @{}
foreach ($file in Get-ChildItem -LiteralPath $equipment -File) {
    $original[$file.Name] = (Get-FileHash -LiteralPath $file.FullName).Hash
}

$conflict = Join-Path $equipment 'EquipmentEx.Global.transmogex-stock.bak'
Set-Content -LiteralPath $conflict -Value 'Existing local backup'
Assert-BackupFails 'Existing backup differs from stock'
if ((Get-Content -LiteralPath $conflict) -cne 'Existing local backup' -or
    (Test-Path -LiteralPath (Join-Path $equipment 'EquipmentEx.transmogex-stock.bak'))) {
    throw 'A conflicting backup was overwritten or produced a partial backup set.'
}
Remove-Item -LiteralPath $conflict
$backups = @(& $backupCommand -GameRoot $game)
$timestamps = (Get-Item -LiteralPath $backups).LastWriteTimeUtc
$reused = @(& $backupCommand -GameRoot $game)
if ((Compare-Object $backups $reused) -or
    (Compare-Object $timestamps (Get-Item -LiteralPath $backups).LastWriteTimeUtc)) {
    throw 'A repeat backup changed the existing backup files.'
}

foreach ($directory in 'archive', 'bin', 'r6', 'red4ext') {
    Copy-Item -LiteralPath (Join-Path $expanded $directory) -Destination $game -Recurse -Force
}
$changed = foreach ($file in Get-ChildItem -LiteralPath $equipment -File) {
    if ($file.Extension -ceq '.bak') { continue }
    if ((Get-FileHash -LiteralPath $file.FullName).Hash -cne $original[$file.Name]) { $file.Name }
}
if (Compare-Object $scripts $changed) { throw 'The overlay replaced an unexpected set of Equipment-EX files.' }
foreach ($name in $scripts) {
    $target = Join-Path $equipment $name
    $patch = Join-Path $repo "mod/TransmogEX/r6/scripts/EquipmentEx/$name"
    $backup = [IO.Path]::ChangeExtension($target, '.transmogex-stock.bak')
    if ((Get-FileHash -LiteralPath $target).Hash -cne (Get-FileHash -LiteralPath $patch).Hash -or
        (Get-FileHash -LiteralPath $backup).Hash -cne $original[$name]) {
        throw "Overlay or backup contents are incorrect for $name."
    }
}
Assert-BackupFails 'Expected the stock Equipment-EX 1.3.3 script'
Write-Output "Direct-install archive, overlay, and stock backup fixtures passed in $fixture"
