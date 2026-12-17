#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $GameRoot,
    [string] $OriginalScript,
    [string] $StageRoot,
    [switch] $StockTest
)

$ErrorActionPreference = 'Stop'
$GameRoot = (Resolve-Path -LiteralPath $GameRoot).Path
$repository = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$packagedStage = Join-Path $repository 'game'
$isPackage = Test-Path -LiteralPath (Join-Path $packagedStage 'red4ext/plugins/TransmogEX/TransmogEX.dll') -PathType Leaf
$stage = if ($StageRoot) {
    (Resolve-Path -LiteralPath $StageRoot).Path
} elseif ($isPackage) {
    (Resolve-Path -LiteralPath $packagedStage).Path
} else {
    Join-Path $repository 'out/stage'
}
$equipment = 'r6/scripts/EquipmentEx/EquipmentEx.reds'
$equipmentGlobal = 'r6/scripts/EquipmentEx/EquipmentEx.Global.reds'
$plugin = 'red4ext/plugins/TransmogEX'
$module = "$plugin/Scripts/PresetMigration/PresetMigration.reds"
# The published 0.2.0-alpha.1 files, hashed as UTF-8 with LF line endings.
$retiredScripts = [ordered]@{
    'EditControls.reds'        = '8BC3A7AD53E2DDAEFB366497707D807C0C1D0CF0BCFFB83D31BDCD5754282B5C'
    'Interactions.reds'        = '9FA7DC728A59FFE04AA3D7D43BE499D4DCAFA901CD570740648606069BB5E5C7'
    'NativePresetService.reds' = 'F21290AD3F6E85301BFD1C1FE0D026ED5646A7F99A73DC98415CF383236D8767'
    'PresetMigration.reds'     = '53CDBA87852CFE34922E0A01F0BF19FE575ABD052398229BEED67E6A57F182D4'
    'PresetPanel.reds'         = '81574543ED84142933ADB28FEB2BDE3AD3C9F8284511806FF5FF313D4F0C4872'
    'Presets.reds'             = '14477F6A1B43E29FB24EEC76ED46B892529307CF9039372C044F0B317C8A391E'
    'UninstallSave.reds'       = '89C2F71DEA401762A523D30808412933D7029B88ABFEB1C58619A3F0ACF853C3'
}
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

function Get-ScriptHash([string] $Path) {
    $source = [IO.File]::ReadAllText($Path).Replace("`r`n", "`n")
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($source)))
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
$retired = [Collections.Generic.List[string]]::new()
if (!$StockTest) {
    foreach ($name in $retiredScripts.Keys) {
        $relative = "$plugin/Scripts/Wardrobe/$name"
        $current = Join-Path $GameRoot $relative
        if (Test-Path -LiteralPath $current) {
            if (!(Test-Path -LiteralPath $current -PathType Leaf) -or (Get-ScriptHash $current) -ne $retiredScripts[$name]) {
                throw "Unrecognized retired script: $current. Review and back it up outside the script paths before retrying."
            }
            $retired.Add($relative)
        }
    }
}
$installedGlobal = Join-Path $GameRoot $equipmentGlobal
$replacementGlobal = Join-Path $PSScriptRoot 'EquipmentEx.Global.reds'
$installedGlobalHash = Get-Hash $installedGlobal
$replacementGlobalHash = Get-Hash $replacementGlobal
$knownGlobalHash = if (Test-Path -LiteralPath $lastGlobalHash) { (Get-Content -LiteralPath $lastGlobalHash -Raw).Trim() }
if ($installedGlobalHash -notin @($stockGlobalHash, $replacementGlobalHash, $knownGlobalHash) -and
    (Get-ScriptHash $installedGlobal) -ne '0B899282453ACDC411D76612CB7D8C7229AF4C471403BFD41B95F17DC7B82D66') {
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
if ($installedHash -notin @($stockHash, $replacementHash, $previousTrialHash, $knownHash) -and
    (Get-ScriptHash $installed) -ne 'DA333B85516FCDC19AE915EC54591108C2CE43846DE7E86D75DACF8019A4AFDA') {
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
    if ($relative.StartsWith("$plugin/Scripts/Wardrobe/", [StringComparison]::OrdinalIgnoreCase) -and
        $retiredScripts.Contains($file.Name)) {
        throw "Obsolete script in stage: $relative. Create a fresh Release stage."
    }
    $files[$relative] = $file.FullName
}
$files[$module] = Join-Path $PSScriptRoot 'PresetMigration.reds'
$files[$equipment] = $replacement
$files[$equipmentGlobal] = $replacementGlobal
$rollback = Join-Path $deployments ([guid]::NewGuid().ToString('N'))
foreach ($relative in @($files.Keys) + @($retired)) {
    $current = Join-Path $GameRoot $relative
    if (Test-Path -LiteralPath $current -PathType Leaf) {
        Install-File $current (Join-Path $rollback $relative)
    }
}

$written = [Collections.Generic.List[string]]::new()
$previousHashes = @{}
foreach ($marker in $lastHash, $lastGlobalHash) {
    if (Test-Path -LiteralPath $marker -PathType Leaf) {
        $previousHashes[$marker] = [IO.File]::ReadAllBytes($marker)
    }
}
$updatedMarkers = [Collections.Generic.List[string]]::new()
try {
    if (Get-Process -Name Cyberpunk2077 -ErrorAction SilentlyContinue) { throw 'Cyberpunk 2077 started during backup.' }
    foreach ($relative in $retired) {
        $current = Join-Path $GameRoot $relative
        $saved = Join-Path $rollback $relative
        if ((Get-Hash $current) -ne (Get-Hash $saved) -or
            (Get-ScriptHash $saved) -ne $retiredScripts[(Split-Path -Leaf $relative)]) {
            throw "Retired script changed during backup: $current"
        }
        Remove-Item -LiteralPath $current
        $written.Add($relative)
    }
    foreach ($relative in $files.Keys) {
        Install-File $files[$relative] (Join-Path $GameRoot $relative)
        $written.Add($relative)
    }
    $updatedMarkers.Add($lastHash)
    [IO.File]::WriteAllText($lastHash, $replacementHash)
    $updatedMarkers.Add($lastGlobalHash)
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
    foreach ($marker in $updatedMarkers) {
        if ($previousHashes.ContainsKey($marker)) {
            [IO.File]::WriteAllBytes($marker, $previousHashes[$marker])
        } elseif (Test-Path -LiteralPath $marker -PathType Leaf) {
            Remove-Item -LiteralPath $marker
        }
    }
    throw
}

Write-Output "Verified original Equipment-EX script backups: $(Split-Path -Parent $stockBackup)"
Write-Output "Previous deployment files: $rollback"
