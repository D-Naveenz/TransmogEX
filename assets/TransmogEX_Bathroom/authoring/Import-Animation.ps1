#Requires -Version 7.4
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $WolvenKit,
    [Parameter(Mandatory)] [string] $GameRoot,
    [Parameter(Mandatory)] [string] $Source,
    [Parameter(Mandatory)] [string] $Animset
)

$ErrorActionPreference = 'Stop'
$tools = Split-Path -Parent (Resolve-Path -LiteralPath $WolvenKit).Path
$sourceFile = Get-Item -LiteralPath $Source
$target = (Resolve-Path -LiteralPath $Animset).Path
$game = Get-Item -LiteralPath (Join-Path $GameRoot 'bin/x64/Cyberpunk2077.exe')
$env:Path = "$tools;$env:Path"
foreach ($name in 'CLI', 'Core', 'Common', 'Modkit', 'RED4') {
    [Reflection.Assembly]::LoadFrom((Join-Path $tools "WolvenKit.$name.dll")) | Out-Null
}

# The Console import command does not expose the animation target or game archives.
$hostType = [Type]::GetType('WolvenKit.CLI.GenericHost, WolvenKit.CLI', $true)
$builder = $hostType.GetMethod('CreateHostBuilder').Invoke($null, [object[]]@(,[string[]]@()))
$builder.ConfigureAppConfiguration({
    param($context, $configuration)
    foreach ($source in $configuration.Sources) {
        if ($source.Path -eq 'appsettings.json') { $source.Optional = $true }
    }
}) | Out-Null
if (![WolvenKit.Core.Compression.Oodle]::Load()) { throw 'WolvenKit could not load a resource decoder.' }

$services = $builder.Build()
try {
    $archives = $services.Services.GetService([WolvenKit.Common.IArchiveManager])
    $archives.LoadGameArchives($game)
    $modkit = $services.Services.GetService([WolvenKit.Common.Interfaces.IModTools])
    $stream = [IO.MemoryStream]::new()
    try {
        $stream.Write([IO.File]::ReadAllBytes($target))
        $stream.Position = 0
        if (!$modkit.ImportAnims($sourceFile, $stream, [WolvenKit.Common.Model.Arguments.GltfImportArgs]::new())) {
            throw "Animation import failed for $Source"
        }
        [IO.File]::WriteAllBytes($target, $stream.ToArray())
    } finally {
        $stream.Dispose()
    }
} finally {
    $services.Dispose()
}
