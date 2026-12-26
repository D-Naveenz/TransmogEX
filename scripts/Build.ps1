#Requires -Version 7.0
[CmdletBinding()]
param(
    [ValidateSet('Check', 'Stage', 'Package', 'Clean', 'Format', 'FormatCheck')]
    [string] $Task = 'Check',
    [string] $CMake = 'cmake',
    [string] $ClangFormat = 'clang-format',
    [string] $Lua,
    [string] $WolvenKit = 'tools/WolvenKit.Console-10.0.0-beta.1/WolvenKit.CLI.exe',
    [string] $ArchivePython = 'tooling/.venv/Scripts/python.exe',
    [switch] $Ninja,
    [string] $ExpectedVersion,
    [string] $ReleaseDirectory = 'out/releases'
)

$ErrorActionPreference = 'Stop'
$repository = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path

function Invoke-Tool([string] $Command, [string[]] $Arguments) {
    & $Command @Arguments | Out-Host
    if ($LASTEXITCODE -ne 0) {
        throw "$Command $($Arguments -join ' ') failed (exit $LASTEXITCODE)."
    }
}

Push-Location -LiteralPath $repository
try {
    if ($Task -in 'Format', 'FormatCheck') {
        $formatter = (Get-Command $ClangFormat -CommandType Application | Select-Object -First 1).Source
        $formatterVersion = & $formatter --version
        if ($LASTEXITCODE -ne 0 -or $formatterVersion -notmatch '^clang-format version 22[.]1[.]3\b') {
            throw 'Formatting requires clang-format 22.1.3. Use -ClangFormat to select its executable.'
        }
        $files = @(git ls-files -- '*.cpp' '*.hpp' | Where-Object { $_ -match '^(native/|tests/native/)' })
        if ($LASTEXITCODE -ne 0 -or !$files) { throw 'Could not list first-party C++ files.' }
        $formatOptions = @(if ($Task -eq 'Format') { '-i' } else { '--dry-run'; '--Werror' })
        Invoke-Tool $formatter ($formatOptions + $files)
        return
    }

    $cmakePath = (Get-Command $CMake -CommandType Application | Select-Object -First 1).Source
    $ctest = Join-Path (Split-Path -Parent $cmakePath) 'ctest.exe'
    $configure = if ($Ninja) { 'windows-x64-ninja' } else { 'windows-x64' }
    $presetPrefix = if ($Ninja) { 'ninja-x64' } else { 'x64' }
    $build = "out/build/$configure"
    if ($Task -eq 'Clean') {
        if (Test-Path -LiteralPath "$build/CMakeCache.txt" -PathType Leaf) {
            foreach ($configuration in 'debug', 'release') {
                Invoke-Tool $cmakePath @('--build', '--preset', "$presetPrefix-$configuration", '--target', 'clean')
            }
        }
        return
    }
    $configureOptions = @('--preset', $configure, '-DBUILD_TESTING=ON')
    if ($Lua) {
        $luaPath = (Resolve-Path -LiteralPath $Lua).Path
        $configureOptions += "-DTRANSMOGEX_LUA:FILEPATH=$luaPath"
    }
    $hasArchiveTools = (Test-Path -LiteralPath $WolvenKit -PathType Leaf) -and
        (Test-Path -LiteralPath $ArchivePython -PathType Leaf)
    if (!$hasArchiveTools -and $Task -in 'Stage', 'Package') {
        throw 'Staging the bathroom archive requires WolvenKit Console 10.0.0-beta.1 and uv sync --project tooling --locked. See docs/development.md.'
    }
    if ($hasArchiveTools) {
        $configureOptions += "-DTRANSMOGEX_WOLVENKIT:FILEPATH=$((Resolve-Path -LiteralPath $WolvenKit).Path)"
        $configureOptions += "-DTRANSMOGEX_ARCHIVE_PYTHON:FILEPATH=$((Resolve-Path -LiteralPath $ArchivePython).Path)"
    }
    Invoke-Tool $cmakePath $configureOptions

    $version = (Get-Content -LiteralPath "$build/TransmogEX-version.txt" -Raw).Trim()
    if ($ExpectedVersion -and $ExpectedVersion -cne $version) {
        throw "Version tag '$ExpectedVersion' does not match the CMake version '$version'."
    }

    $configurations = if ($Task -eq 'Stage') { @('release') } else { @('debug', 'release') }
    foreach ($configuration in $configurations) {
        $preset = "$presetPrefix-$configuration"
        Invoke-Tool $cmakePath @('--build', '--preset', $preset)
        $testOptions = @('--preset', $preset)
        if ($Lua) {
            $testListing = & $ctest @testOptions --show-only=json-v1
            if ($LASTEXITCODE -ne 0) { throw "Could not list tests for $preset." }
            $registered = ($testListing | ConvertFrom-Json).tests.name
            foreach ($required in 'transmogex.plugin_binary', 'transmogex.preset_catalog', 'transmogex.clothing', 'transmogex.presets', 'transmogex.window', 'transmogex.calibration', 'transmogex.bathroom_camera') {
                if ($required -cnotin $registered) { throw "$preset is missing $required." }
            }
        }
        Invoke-Tool $ctest $testOptions
    }

    if ($hasArchiveTools) {
        Invoke-Tool $cmakePath @('--build', '--preset', "$presetPrefix-release", '--target', 'transmogex_bathroom_archive')
    }
    if ($Task -eq 'Stage') {
        $stage = Join-Path $repository "out/staging/$([guid]::NewGuid().ToString('N'))"
        Invoke-Tool $cmakePath @('--install', $build, '--config', 'Release', '--prefix', $stage)
        Write-Output $stage
    } elseif ($Task -eq 'Package') {
        & (Join-Path $PSScriptRoot 'Package-Prerelease.ps1') -CMake $cmakePath -BuildDirectory $build -OutputDirectory $ReleaseDirectory
    }
}
finally {
    Pop-Location
}
