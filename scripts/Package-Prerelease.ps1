#Requires -Version 7.0
[CmdletBinding()]
param(
    [string] $CMake = 'cmake',
    [string] $BuildDirectory = 'out/build/windows-x64',
    [string] $OutputDirectory = 'out/releases'
)

$ErrorActionPreference = 'Stop'
$repository = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$build = [IO.Path]::GetFullPath($BuildDirectory, $repository)
$version = (Get-Content -LiteralPath (Join-Path $build 'TransmogEX-version.txt') -Raw).Trim()
$sourceVersion = (Get-Content -LiteralPath (Join-Path $repository 'VERSION') -Raw).Trim()
if ($sourceVersion -cne $version) {
    throw 'The Release build version differs from VERSION. Rebuild before packaging.'
}
if ($version -notmatch '^\d+\.\d+\.\d+(-alpha\.[1-9][0-9]*)?$') {
    throw "Unexpected release version: $version"
}
$name = "TransmogEX-$version"
$output = [IO.Path]::GetFullPath($OutputDirectory, $repository)
$archive = Join-Path $output "$name.zip"
$checksum = Join-Path $output "$name.sha256"
if ((Test-Path -LiteralPath $archive) -or (Test-Path -LiteralPath $checksum)) {
    throw "Release artifacts already exist for $version."
}
$stage = Join-Path $output "$name-$([guid]::NewGuid().ToString('N'))"
[IO.Directory]::CreateDirectory($stage) | Out-Null

& $CMake --install $build --config Release --prefix (Join-Path $stage 'game')
if ($LASTEXITCODE -ne 0) {
    throw 'Could not stage the Release build.'
}
$compatibility = Join-Path $stage 'compatibility'
[IO.Directory]::CreateDirectory($compatibility) | Out-Null
Copy-Item -LiteralPath (Join-Path $repository 'compatibility/EquipmentEx') -Destination $compatibility -Recurse
foreach ($file in @('README.md', 'CHANGELOG.md', 'LICENSE.txt', 'VERSION')) {
    Copy-Item -LiteralPath (Join-Path $repository $file) -Destination $stage
}
Copy-Item -LiteralPath (Join-Path $repository 'docs') -Destination $stage -Recurse
$api = Join-Path $stage 'scripts/redscript'
[IO.Directory]::CreateDirectory($api) | Out-Null
Copy-Item -LiteralPath (Join-Path $repository 'scripts/redscript/README.md') -Destination $api

$plugin = 'game/red4ext/plugins/TransmogEX'
$expected = @(
    "$plugin/TransmogEX.dll"
    "$plugin/licenses/LICENSE.txt"
    "$plugin/licenses/RED4ext.SDK-LICENSE.md"
    "$plugin/licenses/RED4ext.SDK-THIRD_PARTY_LICENSES.md"
    'game/r6/input/TransmogEX.xml'
    'README.md'
    'CHANGELOG.md'
    'LICENSE.txt'
    'VERSION'
    'scripts/redscript/README.md'
)
foreach ($source in @(
    @{ Root = 'scripts/redscript'; Filter = '*.reds'; Target = "$plugin/Scripts" }
    @{ Root = 'scripts/cet'; Filter = '*.lua'; Target = 'game/bin/x64/plugins/cyber_engine_tweaks/mods/TransmogEX' }
    @{ Root = 'compatibility/EquipmentEx'; Filter = '*'; Target = 'compatibility/EquipmentEx' }
    @{ Root = 'docs'; Filter = '*'; Target = 'docs' }
)) {
    $root = Join-Path $repository $source.Root
    $expected += Get-ChildItem -LiteralPath $root -File -Recurse -Filter $source.Filter | ForEach-Object {
        "$($source.Target)/" + [IO.Path]::GetRelativePath($root, $_.FullName).Replace('\', '/')
    }
}

$pending = "$stage.zip"
[IO.Compression.ZipFile]::CreateFromDirectory($stage, $pending)
$zip = [IO.Compression.ZipFile]::OpenRead($pending)
try {
    $actual = @($zip.Entries | Where-Object Name | ForEach-Object { $_.FullName.Replace('\', '/') })
    $differences = Compare-Object ($expected | Sort-Object) ($actual | Sort-Object) -CaseSensitive
    if ($differences) {
        throw "Package entries differ from the expected files: $($differences.InputObject -join ', ')."
    }
}
finally {
    $zip.Dispose()
}
$hash = (Get-FileHash -LiteralPath $pending -Algorithm SHA256).Hash.ToLowerInvariant()
[IO.File]::Move($pending, $archive)
try {
    [IO.File]::WriteAllText($checksum, "$hash  $name.zip`n", [Text.Encoding]::ASCII)
}
catch {
    Remove-Item -LiteralPath $archive
    throw
}
Write-Output $archive
Write-Output $checksum
