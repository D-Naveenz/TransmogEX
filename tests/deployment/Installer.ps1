#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Package,
    [Parameter(Mandatory)] [string] $PreviousPackage,
    [Parameter(Mandatory)] [string] $StockEquipmentEx
)

$ErrorActionPreference = 'Stop'
$repository = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$testRoot = Join-Path $repository "out/installer-test-$([guid]::NewGuid().ToString('N'))"
$currentPackage = Join-Path $testRoot 'current'
$oldPackage = Join-Path $testRoot 'previous'
$installedEquipment = 'r6/scripts/EquipmentEx'
$plugin = 'red4ext/plugins/TransmogEX'
$inputMapping = 'r6/input/TransmogEX.xml'
$cet = 'bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX'
$installer = 'compatibility/EquipmentEx/Deploy-EquipmentExCompatibility.ps1'
$stockEquipment = (Resolve-Path -LiteralPath $StockEquipmentEx).Path

Expand-Archive -LiteralPath $Package -DestinationPath $currentPackage
Expand-Archive -LiteralPath $PreviousPackage -DestinationPath $oldPackage

function New-Fixture([string] $Name) {
    $game = Join-Path $testRoot $Name
    New-Item -ItemType Directory -Path (Join-Path $game $installedEquipment) -Force | Out-Null
    foreach ($file in 'EquipmentEx.reds', 'EquipmentEx.Global.reds') {
        Copy-Item -LiteralPath (Join-Path $stockEquipment $file) -Destination (Join-Path $game $installedEquipment)
    }
    return $game
}

function Get-RuntimeFiles([string] $Game) {
    foreach ($root in $installedEquipment, $plugin, $cet, $inputMapping) {
        $path = Join-Path $Game $root
        if (Test-Path -LiteralPath $path) {
            Get-ChildItem -LiteralPath $path -Recurse -File | ForEach-Object {
                $relative = [IO.Path]::GetRelativePath($Game, $_.FullName)
                "$relative $((Get-FileHash -LiteralPath $_.FullName).Hash)"
            }
        }
    }
}

function Assert-RuntimeFiles([string] $Game, [string[]] $Expected) {
    $differences = Compare-Object ($Expected | Sort-Object) (Get-RuntimeFiles $Game | Sort-Object)
    if ($differences) { throw "Unexpected runtime files in ${Game}: $($differences.InputObject -join ', ')" }
}

function Assert-InstallFails([string] $Game, [string] $Pattern) {
    try {
        & (Join-Path $currentPackage $installer) -GameRoot $Game
    }
    catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw }
        return
    }
    throw "Expected installation to fail: $Game"
}

$clean = New-Fixture 'clean'
$stock = @(Get-RuntimeFiles $clean)
& (Join-Path $currentPackage $installer) -GameRoot $clean
$deployed = @(Get-RuntimeFiles $clean)
if (!(Test-Path -LiteralPath (Join-Path $clean "$plugin/Scripts/PresetMigration/PresetMigration.reds"))) {
    throw 'The optional migration adapter was not installed in its namespace directory.'
}

$upgrade = New-Fixture 'upgrade'
& (Join-Path $oldPackage $installer) -GameRoot $upgrade
$oldScript = Join-Path $upgrade "$plugin/Scripts/Wardrobe/Presets.reds"
$original = [IO.File]::ReadAllText($oldScript)
[IO.File]::AppendAllText($oldScript, "`n// local edit")
$custom = @(Get-RuntimeFiles $upgrade)
Assert-InstallFails $upgrade 'Unrecognized retired script'
Assert-RuntimeFiles $upgrade $custom
[IO.File]::WriteAllText($oldScript, $original.Replace("`r`n", "`n"))

$blocker = Join-Path $upgrade "$plugin/Scripts/Features/Wardrobe/PresetPanel.reds"
New-Item -ItemType Directory -Path $blocker -Force | Out-Null
$beforeFailure = @(Get-RuntimeFiles $upgrade)
Assert-InstallFails $upgrade 'Move'
Assert-RuntimeFiles $upgrade $beforeFailure
Remove-Item -LiteralPath $blocker

& (Join-Path $currentPackage $installer) -GameRoot $upgrade
Assert-RuntimeFiles $upgrade $deployed
& (Join-Path $currentPackage $installer) -GameRoot $upgrade
Assert-RuntimeFiles $upgrade $deployed
& (Join-Path $currentPackage $installer) -GameRoot $upgrade -StockTest
$restored = @(Get-RuntimeFiles $upgrade)
if (Compare-Object $stock ($restored | Where-Object { $_ -like 'r6\scripts\EquipmentEx\*' })) {
    throw 'Stock Equipment-EX did not restore.'
}
foreach ($entry in "$plugin/TransmogEX.dll", "$cet/init.lua", $inputMapping) {
    if (Test-Path -LiteralPath (Join-Path $upgrade $entry)) { throw "Entry point was not archived: $entry" }
}
Write-Output "Installer fixtures passed in $testRoot"
