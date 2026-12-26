#Requires -Version 7.0
[CmdletBinding()]
param([Parameter(Mandatory)] [ValidateRange(1, [int]::MaxValue)] [int] $PullRequest)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
. (Join-Path $PSScriptRoot 'ReleaseVersion.ps1')

$path = "repos/$env:GH_REPO/pulls/$PullRequest"
$prJson = & gh api $path
if ($LASTEXITCODE -ne 0) { throw "Could not read PR #$PullRequest." }
$pr = $prJson | ConvertFrom-Json
$commit = $pr.merge_commit_sha
if (!$pr.merged -or $pr.base.ref -cne 'master' -or $pr.base.repo.full_name -cne $env:GH_REPO -or
    $commit -cnotmatch '^[0-9a-f]{40}$') {
    throw "PR #$PullRequest must be merged into this repository's master branch."
}

$files = @(& gh api --paginate "$path/files?per_page=100" --jq '.[].filename')
if ($LASTEXITCODE -ne 0) { throw "Could not list the files changed by PR #$PullRequest." }
if ('VERSION' -cnotin $files) { throw "PR #$PullRequest did not update VERSION." }

Invoke-ReleaseGit @('fetch', 'origin', '+refs/heads/master:refs/remotes/origin/master') | Out-Host
Invoke-ReleaseGit @('merge-base', '--is-ancestor', $commit, 'refs/remotes/origin/master')
$version = (Invoke-ReleaseGit @('show', "${commit}:VERSION")).Trim()
if (![regex]::Match($version, $ReleaseVersionPattern).Groups['alpha'].Success) {
    throw "PR #$PullRequest must set VERSION to an alpha prerelease, such as 0.3.0-alpha.1."
}
@("commit=$commit", "version=$version") | Add-Content -LiteralPath $env:GITHUB_OUTPUT -Encoding utf8
Write-Output "Release $version uses merge commit $commit from PR #$PullRequest."
