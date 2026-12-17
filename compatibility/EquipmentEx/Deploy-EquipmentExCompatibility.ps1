#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $GameRoot,
    [string] $OriginalScript,
    [switch] $StockTest
)

$ErrorActionPreference = 'Stop'
$GameRoot = (Resolve-Path -LiteralPath $GameRoot).Path
$repository = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$packagedStage = Join-Path $repository 'game'
$isPackage = Test-Path -LiteralPath (Join-Path $packagedStage 'red4ext/plugins/TransmogEX/TransmogEX.dll') -PathType Leaf
$stage = if ($isPackage) {
    (Resolve-Path -LiteralPath $packagedStage).Path
} else {
    (Resolve-Path -LiteralPath (Join-Path $repository 'out/stage')).Path
}
$equipment = 'r6/scripts/EquipmentEx/EquipmentEx.reds'
$equipmentGlobal = 'r6/scripts/EquipmentEx/EquipmentEx.Global.reds'
$plugin = 'red4ext/plugins/TransmogEX'
$module = "$plugin/Scripts/Wardrobe/PresetMigration.reds"
$stockHash = 'CE00AC4005E29034F99D9EFF005028422348BE4FF17354F2D9FDE1D86006FFD6'
$stockGlobalHash = 'A072DB36761375077285F5635599C9FF118AC3B1E0125144015CBCAE261DC620'
$previousTrialHash = '3FB69E7DF4D5C1A4026DCB6E184E4A27603B9BBB9A49C0DD25CFD2E207878F70'
$rootKey = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($GameRoot)))
$deployments = if ($isPackage) {
    Join-Path $GameRoot 'red4ext/transmogex-backups/equipment-ex-deployments'
} else {
    Join-Path $repository "out/equipment-ex-deployments/$rootKey"
}
$stockBackup = Join-Path $deployments 'original/EquipmentEx.reds'
$lastHash = Join-Path $deployments 'deployed.sha256'
$stockGlobalBackup = Join-Path $deployments 'original/EquipmentEx.Global.reds'
$lastGlobalHash = Join-Path $deployments 'deployed-global.sha256'

function Get-Hash([string] $Path) {
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
}

function Install-File([string] $Source, [string] $Destination) {
    $directory = Split-Path -Parent $Destination
    [IO.Directory]::CreateDirectory($directory) | Out-Null
    $pending = Join-Path $directory ([guid]::NewGuid().ToString() + '.tmp')
    try {
        Copy-Item -LiteralPath $Source -Destination $pending
        if ((Get-Hash $Source) -ne (Get-Hash $pending)) { throw "Copy verification failed for $Destination" }
        # Replacing the directory entry preserves Vortex's staging copy if the original has a hard link.
        [IO.File]::Move($pending, $Destination, $true)
    }
    finally {
        if (Test-Path -LiteralPath $pending) { Remove-Item -LiteralPath $pending }
    }
}

if (Get-Process -Name Cyberpunk2077 -ErrorAction SilentlyContinue) { throw 'Exit Cyberpunk 2077 before deploying.' }
if (Test-Path -LiteralPath (Join-Path $GameRoot 'r6/scripts/TransmogEX')) {
    throw 'Remove the previous TransmogEX script layout before deploying to avoid duplicate declarations.'
}
$installedGlobal = Join-Path $GameRoot $equipmentGlobal
$replacementGlobal = Join-Path $PSScriptRoot 'EquipmentEx.Global.reds'
$installedGlobalHash = Get-Hash $installedGlobal
$replacementGlobalHash = Get-Hash $replacementGlobal
$knownGlobalHash = if (Test-Path -LiteralPath $lastGlobalHash) { (Get-Content -LiteralPath $lastGlobalHash -Raw).Trim() }
if ($installedGlobalHash -notin @($stockGlobalHash, $replacementGlobalHash, $knownGlobalHash)) {
    throw 'The installed EquipmentEx.Global.reds does not match the pinned original or a known TransmogEX replacement.'
}
if (!(Test-Path -LiteralPath $stockGlobalBackup) -and $installedGlobalHash -eq $stockGlobalHash) {
    Install-File $installedGlobal $stockGlobalBackup
}
if (!(Test-Path -LiteralPath $stockGlobalBackup) -or (Get-Hash $stockGlobalBackup) -ne $stockGlobalHash) {
    throw "Original backup verification failed: $stockGlobalBackup"
}
$installed = Join-Path $GameRoot $equipment
$replacement = Join-Path $PSScriptRoot 'EquipmentEx.reds'
$installedHash = Get-Hash $installed
$replacementHash = Get-Hash $replacement
$knownHash = if (Test-Path -LiteralPath $lastHash) { (Get-Content -LiteralPath $lastHash -Raw).Trim() }
if ($installedHash -notin @($stockHash, $replacementHash, $previousTrialHash, $knownHash)) {
    throw 'The installed EquipmentEx.reds does not match the pinned original or a known TransmogEX replacement.'
}
if (!(Test-Path -LiteralPath $stockBackup)) {
    $original = if ($installedHash -eq $stockHash) { $installed } else { $OriginalScript }
    if (!$original -or (Get-Hash $original) -ne $stockHash) {
        throw 'Supply the untouched Equipment-EX 1.3.3 EquipmentEx.reds using -OriginalScript.'
    }
    Install-File $original $stockBackup
}
if ((Get-Hash $stockBackup) -ne $stockHash) { throw "Original backup verification failed: $stockBackup" }

if ($StockTest) {
    $disabled = Join-Path $deployments ('stock-test-' + (Get-Date -Format 'yyyyMMdd-HHmmss-ffff'))
    $transmogFiles = @(
        "$plugin/TransmogEX.dll"
        'bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX/init.lua'
        'r6/input/TransmogEX.xml'
    )
    Install-File $installed (Join-Path $disabled $equipment)
    Install-File $installedGlobal (Join-Path $disabled $equipmentGlobal)
    $moved = [Collections.Generic.List[string]]::new()
    try {
        Install-File $stockBackup $installed
        Install-File $stockGlobalBackup $installedGlobal
        foreach ($relative in $transmogFiles) {
            $current = Join-Path $GameRoot $relative
            if (Test-Path -LiteralPath $current -PathType Leaf) {
                $target = Join-Path $disabled $relative
                [IO.Directory]::CreateDirectory((Split-Path -Parent $target)) | Out-Null
                Move-Item -LiteralPath $current -Destination $target
                $moved.Add($relative)
            }
        }
        if ((Get-Hash $installed) -ne $stockHash -or (Get-Hash $installedGlobal) -ne $stockGlobalHash) {
            throw 'Stock Equipment-EX verification failed.'
        }
    }
    catch {
        foreach ($relative in $moved) {
            Move-Item -LiteralPath (Join-Path $disabled $relative) -Destination (Join-Path $GameRoot $relative)
        }
        Install-File (Join-Path $disabled $equipment) $installed
        Install-File (Join-Path $disabled $equipmentGlobal) $installedGlobal
        throw
    }
    Write-Output "Stock Equipment-EX verified. TransmogEX entry points archived at: $disabled"
    return
}

if (!(Test-Path -LiteralPath (Join-Path $stage "$plugin/TransmogEX.dll") -PathType Leaf)) {
    throw 'Build and stage TransmogEX Release first.'
}
$files = [ordered]@{}
foreach ($file in Get-ChildItem -LiteralPath $stage -File -Recurse) {
    $relative = [IO.Path]::GetRelativePath($stage, $file.FullName).Replace('\', '/')
    if ($relative -notmatch '^(red4ext/plugins/TransmogEX/|bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX/|r6/input/TransmogEX\.xml$)') {
        throw "Unexpected staged file: $relative"
    }
    $files[$relative] = $file.FullName
}
$files[$module] = Join-Path $PSScriptRoot 'PresetMigration.reds'
$files[$equipment] = $replacement
$files[$equipmentGlobal] = $replacementGlobal
$rollback = Join-Path $deployments (Get-Date -Format 'yyyyMMdd-HHmmss-ffff')
foreach ($relative in $files.Keys) {
    $current = Join-Path $GameRoot $relative
    if (Test-Path -LiteralPath $current -PathType Leaf) {
        Install-File $current (Join-Path $rollback $relative)
    }
}

$written = [Collections.Generic.List[string]]::new()
try {
    if (Get-Process -Name Cyberpunk2077 -ErrorAction SilentlyContinue) { throw 'Cyberpunk 2077 started during backup.' }
    foreach ($relative in $files.Keys) {
        Install-File $files[$relative] (Join-Path $GameRoot $relative)
        $written.Add($relative)
    }
    [IO.File]::WriteAllText($lastHash, $replacementHash)
    [IO.File]::WriteAllText($lastGlobalHash, $replacementGlobalHash)
}
catch {
    foreach ($relative in $written) {
        $current = Join-Path $GameRoot $relative
        $saved = Join-Path $rollback $relative
        if (Test-Path -LiteralPath $saved -PathType Leaf) {
            Install-File $saved $current
        }
        else {
            Remove-Item -LiteralPath $current
        }
    }
    throw
}

Write-Output "Verified original Equipment-EX script backups: $(Split-Path -Parent $stockBackup)"
Write-Output "Previous deployment files: $rollback"
