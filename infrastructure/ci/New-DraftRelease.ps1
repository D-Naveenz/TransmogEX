#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Version,
    [Parameter(Mandatory)] [ValidatePattern('^[0-9a-f]{40}$')] [string] $Commit,
    [Parameter(Mandatory)] [string] $Assets
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
. (Join-Path $PSScriptRoot 'ReleaseVersion.ps1')

function Invoke-ReleaseGh([string[]] $Arguments) {
    $result = & gh @Arguments
    if ($LASTEXITCODE -ne 0) { throw "gh $($Arguments -join ' ') failed (exit $LASTEXITCODE)." }
    $result
}

function Assert-Checksum([string] $Archive, [string] $Checksum) {
    $hash = (Get-FileHash -LiteralPath $Archive -Algorithm SHA256).Hash.ToLowerInvariant()
    if ((Get-Content -LiteralPath $Checksum -Raw).TrimEnd() -cne "$hash  $zipName") {
        throw "Checksum mismatch for $Archive."
    }
}

if (![regex]::Match($Version, $ReleaseVersionPattern).Groups['alpha'].Success) { throw "Invalid prerelease: $Version" }
$zipName = "TransmogEX-$Version.zip"
$checksumName = "TransmogEX-$Version.sha256"
$archive = Join-Path $Assets $zipName
$checksum = Join-Path $Assets $checksumName
Assert-Checksum $archive $checksum

Invoke-ReleaseGit @('fetch', 'origin', '+refs/heads/master:refs/remotes/origin/master', '--tags') | Out-Host
Invoke-ReleaseGit @('merge-base', '--is-ancestor', $Commit, 'refs/remotes/origin/master')
if ((Invoke-ReleaseGit @('show', "${Commit}:VERSION")).Trim() -cne $Version) {
    throw "Version commit $Commit does not contain $Version."
}
$releaseTag = "refs/tags/$Version"
$present = @(Invoke-ReleaseGit @('tag', '--list', $Version))
if ($present) {
    if ((Invoke-ReleaseGit @('rev-parse', "${releaseTag}^{commit}")) -cne $Commit) {
        throw "Tag $Version already points to a different commit."
    }
} else {
    Invoke-ReleaseGh @('api', '--method', 'POST', "repos/$env:GH_REPO/git/refs", '-f', "ref=$releaseTag", '-f', "sha=$Commit") | Out-Null
}

$select = ".[] | select(.tag_name == `"$Version`")"
$release = Invoke-ReleaseGh @('api', '--paginate', "repos/$env:GH_REPO/releases?per_page=100", '--jq', $select) | ConvertFrom-Json
if ($release -and !$release.draft) {
    Write-Output "Release $Version is already published."
    return
}
if (!$release) {
    Invoke-ReleaseGh @('release', 'create', $Version, '--verify-tag', '--draft', '--prerelease', '--generate-notes', '--title', "TransmogEX $Version")
}

$names = @($release.assets.name)
if ($zipName -in $names) {
    # A rerun may rebuild a byte-different ZIP. Preserve the original verified upload.
    $existing = Join-Path $Assets 'existing'
    New-Item -ItemType Directory -Force -Path $existing | Out-Null
    Invoke-ReleaseGh @('release', 'download', $Version, '--pattern', $zipName, '--dir', $existing)
    $existingArchive = Join-Path $existing $zipName
    if ($checksumName -in $names) {
        Invoke-ReleaseGh @('release', 'download', $Version, '--pattern', $checksumName, '--dir', $existing)
        Assert-Checksum $existingArchive (Join-Path $existing $checksumName)
        return
    }
    $hash = (Get-FileHash -LiteralPath $existingArchive -Algorithm SHA256).Hash.ToLowerInvariant()
    $checksum = Join-Path $existing $checksumName
    [IO.File]::WriteAllText([IO.Path]::GetFullPath($checksum), "$hash  $zipName`n", [Text.Encoding]::ASCII)
} else {
    if ($checksumName -in $names) { throw 'Draft contains a checksum without its ZIP. Review the draft before retrying.' }
    Invoke-ReleaseGh @('release', 'upload', $Version, $archive)
}
Invoke-ReleaseGh @('release', 'upload', $Version, $checksum)
