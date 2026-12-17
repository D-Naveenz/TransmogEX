#Requires -Version 7.0
[CmdletBinding()]
param(
    [ValidateSet('Check', 'Stage', 'Package')]
    [string] $Task = 'Check',
    [string] $CMake = 'cmake',
    [string] $Lua,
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
    $cmakePath = (Get-Command $CMake -CommandType Application).Source
    $ctest = Join-Path (Split-Path -Parent $cmakePath) 'ctest.exe'
    $configure = if ($Ninja) { 'windows-x64-ninja' } else { 'windows-x64' }
    $presetPrefix = if ($Ninja) { 'ninja-x64' } else { 'x64' }
    $build = "out/build/$configure"
    $configureOptions = @('--preset', $configure, '-DBUILD_TESTING=ON')
    if ($Lua) {
        $luaPath = (Resolve-Path -LiteralPath $Lua).Path
        $configureOptions += "-DTRANSMOGEX_LUA:FILEPATH=$luaPath"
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
            foreach ($required in 'transmogex.plugin_binary', 'transmogex.preset_catalog', 'transmogex.clothing', 'transmogex.presets') {
                if ($required -cnotin $registered) { throw "$preset is missing $required." }
            }
        }
        Invoke-Tool $ctest $testOptions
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
