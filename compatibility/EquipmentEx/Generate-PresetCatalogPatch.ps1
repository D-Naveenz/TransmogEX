[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $EquipmentExScripts
)

$ErrorActionPreference = 'Stop'
$inputs = [ordered]@{
    'EquipmentEx.reds' = 'CE00AC4005E29034F99D9EFF005028422348BE4FF17354F2D9FDE1D86006FFD6'
    'EquipmentEx.Global.reds' = 'A072DB36761375077285F5635599C9FF118AC3B1E0125144015CBCAE261DC620'
}
foreach ($file in $inputs.Keys) {
    $path = Join-Path $EquipmentExScripts $file
    if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $inputs[$file]) {
        throw "Unsupported Equipment-EX source: $file. The preset bridge requires the pinned 1.3.3 scripts."
    }
}

function Add-AtAnchor([string] $Text, [string] $Anchor, [string] $Insertion) {
    $index = $Text.IndexOf($Anchor, [StringComparison]::Ordinal)
    if ($index -lt 0 -or $Text.IndexOf($Anchor, $index + $Anchor.Length, [StringComparison]::Ordinal) -ge 0) {
        throw "Expected exactly one Equipment-EX anchor: $Anchor"
    }
    return $Text.Insert($index + $Anchor.Length, $Insertion)
}

$source = Get-Content -LiteralPath (Join-Path $EquipmentExScripts 'EquipmentEx.reds') -Raw
$template = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'PresetCatalog.reds.in') -Raw
$blocks = [regex]::Split($template, '(?m)^// @txex [a-z-]+\r?\n')
if ($blocks.Count -ne 5 -or $blocks[0] -ne '') { throw 'Unexpected preset bridge template layout.' }

$newline = if ($source.Contains("`r`n")) { "`r`n" } else { "`n" }
for ($i = 1; $i -lt $blocks.Count; $i++) {
    $blocks[$i] = $blocks[$i].TrimEnd() -replace '\r?\n', $newline
}
$source = Add-AtAnchor $source ($newline + 'class OutfitSet {') ($newline + $blocks[2] + $newline)
$source = Add-AtAnchor $source ($newline + 'class OutfitState {') ($newline + $blocks[3] + $newline)
$source = Add-AtAnchor $source ($newline + 'public class OutfitSystem extends ScriptableSystem {') ($newline + $blocks[4] + $newline)
$index = $source.IndexOf($newline + 'class OutfitSet {', [StringComparison]::Ordinal)
$source = $source.Insert($index, $newline + $blocks[1] + $newline)

$repository = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$compatibilityRoot = Join-Path $repository 'out/equipment-ex-compat'
$output = Join-Path $compatibilityRoot 'r6/scripts/EquipmentEx'
New-Item -ItemType Directory -Path $output -Force | Out-Null
$patchedFile = Join-Path $output 'EquipmentEx.reds'
[IO.File]::WriteAllText($patchedFile, $source)
$migrationDirectory = Join-Path $compatibilityRoot 'red4ext/plugins/TransmogEX/Scripts/Wardrobe'
New-Item -ItemType Directory -Path $migrationDirectory -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'PresetMigration.reds.in') -Destination (Join-Path $migrationDirectory 'PresetMigration.reds') -Force
Write-Output $patchedFile
