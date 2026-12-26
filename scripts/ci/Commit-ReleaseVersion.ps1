#Requires -Version 7.0
[CmdletBinding()]
param([Parameter(Mandatory)] [ValidateRange(1, [int]::MaxValue)] [int] $PullRequest)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
. (Join-Path $PSScriptRoot 'ReleaseVersion.ps1')

$prJson = & gh api "repos/$env:GH_REPO/pulls/$PullRequest"
if ($LASTEXITCODE -ne 0) { throw "Could not read PR #$PullRequest." }
$pr = $prJson | ConvertFrom-Json
$mergedCommit = $pr.merge_commit_sha
if (!$pr.merged -or $pr.base.ref -cne 'master' -or $pr.base.repo.full_name -ne $env:GH_REPO -or
    $mergedCommit -cnotmatch '^[0-9a-f]{40}$') {
    throw "PR #$PullRequest must be merged into this repository's master branch."
}

$query = @'
mutation($input: CreateCommitOnBranchInput!) {
  createCommitOnBranch(input: $input) {
    commit { oid }
  }
}
'@

function Get-MasterHead {
    Invoke-ReleaseGit @('fetch', 'origin', '+refs/heads/master:refs/remotes/origin/master', '--tags') | Out-Host
    Invoke-ReleaseGit @('rev-parse', 'refs/remotes/origin/master')
}

function Complete-VersionCommit([string] $Commit) {
    $version = (Invoke-ReleaseGit @('show', "${Commit}:VERSION")).Trim()
    if (![regex]::Match($version, $ReleaseVersionPattern).Groups['alpha'].Success -or
        (Invoke-ReleaseGit @('diff-tree', '--no-commit-id', '--name-only', '-r', $Commit)) -cne 'VERSION') {
        throw "The recorded version commit for PR #$PullRequest is invalid: $Commit"
    }
    @("commit=$Commit", "version=$version") | Add-Content -LiteralPath $env:GITHUB_OUTPUT -Encoding utf8
    Write-Output "Release $version uses master version commit $Commit."
}

$head = Get-MasterHead
Invoke-ReleaseGit @('merge-base', '--is-ancestor', $mergedCommit, $head)
foreach ($attempt in 1..5) {
    $existing = Find-ReleaseVersionCommit $PullRequest $mergedCommit $head
    if ($existing) {
        Complete-VersionCommit $existing
        return
    }

    $current = (Invoke-ReleaseGit @('show', "${head}:VERSION")).Trim()
    $version = Get-NextPrereleaseVersion $current @(Invoke-ReleaseGit @('tag', '--list'))
    $payload = @{
        query = $query
        variables = @{ input = @{
            branch = @{ repositoryNameWithOwner = $env:GH_REPO; branchName = 'master' }
            expectedHeadOid = $head
            message = @{
                headline = "Release $version"
                body = "TransmogEX-Release-PR: $PullRequest`nTransmogEX-Release-Merge: $mergedCommit"
            }
            fileChanges = @{ additions = @(@{
                path = 'VERSION'
                contents = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("$version`n"))
            }) }
        } }
    }
    $response = $payload | ConvertTo-Json -Depth 12 -Compress | & gh api graphql --input -
    $commit = if ($LASTEXITCODE -eq 0) { ($response | ConvertFrom-Json).data.createCommitOnBranch.commit.oid }
    $previousHead = $head
    $head = Get-MasterHead
    if ($commit -cmatch '^[0-9a-f]{40}$') {
        Invoke-ReleaseGit @('merge-base', '--is-ancestor', $commit, $head)
        Complete-VersionCommit $commit
        return
    }
    if ($head -ceq $previousHead) {
        throw 'GitHub rejected the VERSION commit. Check the workflow token and master branch rules before retrying.'
    }
    Invoke-ReleaseGit @('merge-base', '--is-ancestor', $mergedCommit, $head)
}
throw 'Master advanced during five version commit attempts. Retry the release for this PR.'
