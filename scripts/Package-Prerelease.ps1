#Requires -Version 7.0
[CmdletBinding()]
param([string] $CMake = 'cmake')

$ErrorActionPreference = 'Stop'
$repository = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$build = Join-Path $repository 'out/build/windows-x64'
$version = (Get-Content -LiteralPath (Join-Path $build 'TransmogEX-version.txt') -Raw).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+-alpha\.\d+$') {
    throw "Unexpected prerelease version: $version"
}
$name = "TransmogEX-$version"
$output = Join-Path $repository 'out/releases'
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
foreach ($file in @('README.md', 'CHANGELOG.md', 'LICENSE.txt')) {
    Copy-Item -LiteralPath (Join-Path $repository $file) -Destination $stage
}
$docs = Join-Path $stage 'docs'
[IO.Directory]::CreateDirectory($docs) | Out-Null
Copy-Item -LiteralPath (Join-Path $repository 'docs/compatibility.md') -Destination $docs
Copy-Item -LiteralPath (Join-Path $repository 'docs/development.md') -Destination $docs
$api = Join-Path $stage 'scripts/redscript'
[IO.Directory]::CreateDirectory($api) | Out-Null
Copy-Item -LiteralPath (Join-Path $repository 'scripts/redscript/README.md') -Destination $api

[IO.Compression.ZipFile]::CreateFromDirectory($stage, $archive)
$hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
Set-Content -LiteralPath $checksum -Value "$hash  $name.zip" -Encoding ascii
Write-Output $archive
Write-Output $checksum
