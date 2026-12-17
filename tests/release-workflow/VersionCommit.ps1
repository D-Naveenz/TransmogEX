#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$fixture = Join-Path $repo "out/release-test-$([guid]::NewGuid().ToString('N'))"
$commitScript = Join-Path $repo 'scripts/ci/Commit-ReleaseVersion.ps1'
. (Join-Path $repo 'scripts/ci/ReleaseVersion.ps1')

if ((Get-NextPrereleaseVersion '0.2.0-alpha.2' @('0.2.0-alpha.9', '0.2.0-alpha.10', '0.3.0-alpha.21')) -cne '0.2.0-alpha.11' -or
    (Get-NextPrereleaseVersion '0.3.0' @('0.2.0-alpha.10')) -cne '0.3.0-alpha.1') {
    throw 'Alpha ordering or series selection is incorrect.'
}

$state = @{ Merge = @{}; Advance = $true; Reject = $false }
$gitExe = (Get-Command git -CommandType Application | Select-Object -First 1).Source
function git {
    if ($args[0] -ceq 'fetch') {
        $head = & $gitExe rev-parse refs/heads/master
        if ($LASTEXITCODE -ne 0) { throw 'The fixture has no master ref.' }
        & $gitExe update-ref refs/remotes/origin/master $head
        return
    }
    & $gitExe @args
}

function gh {
    $global:LASTEXITCODE = 0
    if ($args[0] -eq 'api' -and $args[1] -match '/pulls/(\d+)$') {
        @{
            merged = $true
            merge_commit_sha = $state.Merge[[int] $Matches[1]]
            base = @{ ref = 'master'; repo = @{ full_name = $env:GH_REPO } }
        } | ConvertTo-Json -Depth 4
        return
    }
    if ($args[0] -cne 'api' -or $args[1] -cne 'graphql') { throw "Unexpected GitHub call: $args" }
    $request = ($input | ConvertFrom-Json).variables.input
    if ($state.Reject) { $global:LASTEXITCODE = 1; return }
    if ($state.Advance) {
        $state.Advance = $false
        Invoke-ReleaseGit @('commit', '--allow-empty', '-m', 'A PR merges during the version write') | Out-Null
    }
    if ($request.expectedHeadOid -cne (Invoke-ReleaseGit @('rev-parse', 'HEAD'))) {
        $global:LASTEXITCODE = 1
        return
    }
    if ($request.branch.branchName -cne 'master' -or $request.fileChanges.additions.Count -ne 1 -or
        $request.fileChanges.additions[0].path -cne 'VERSION') { throw 'Unexpected branch or files in the version commit.' }
    [IO.File]::WriteAllBytes((Join-Path $fixture 'VERSION'), [Convert]::FromBase64String($request.fileChanges.additions[0].contents))
    Invoke-ReleaseGit @('add', 'VERSION') | Out-Null
    Invoke-ReleaseGit @('commit', '-m', $request.message.headline, '-m', $request.message.body) | Out-Null
    @{ data = @{ createCommitOnBranch = @{ commit = @{ oid = (Invoke-ReleaseGit @('rev-parse', 'HEAD')) } } } } |
        ConvertTo-Json -Depth 5
}

$previousRepository = $env:GH_REPO
$previousOutput = $env:GITHUB_OUTPUT
$env:GH_REPO = 'local/release-fixture'
$env:GITHUB_OUTPUT = Join-Path $fixture 'outputs.txt'
New-Item -ItemType Directory -Path $fixture | Out-Null
Push-Location -LiteralPath $fixture
try {
    Invoke-ReleaseGit @('init', '-q', '-b', 'master')
    Invoke-ReleaseGit @('config', 'user.name', 'Release fixture')
    Invoke-ReleaseGit @('config', 'user.email', 'release-fixture@example.invalid')
    Invoke-ReleaseGit @('config', 'core.autocrlf', 'false')
    Invoke-ReleaseGit @('config', 'commit.gpgsign', 'false')
    Invoke-ReleaseGit @('remote', 'add', 'origin', $fixture)
    Set-Content -LiteralPath VERSION -Value '0.2.0-alpha.1'
    Invoke-ReleaseGit @('add', 'VERSION')
    Invoke-ReleaseGit @('commit', '-qm', 'Initial release')
    Invoke-ReleaseGit @('tag', '0.2.0-alpha.1')
    foreach ($pr in 1..3) {
        Invoke-ReleaseGit @('commit', '-q', '--allow-empty', '-m', "Merge PR $pr")
        $state.Merge[$pr] = Invoke-ReleaseGit @('rev-parse', 'HEAD')
    }

    & $commitScript -PullRequest 1
    $first = Invoke-ReleaseGit @('rev-parse', 'HEAD')
    if ((Invoke-ReleaseGit @('show', "${first}:VERSION")) -cne '0.2.0-alpha.2' -or
        (Invoke-ReleaseGit @('log', '-1', '--format=%s', "${first}^")) -cne 'A PR merges during the version write') {
        throw 'The first version commit did not use the updated master head.'
    }
    & $commitScript -PullRequest 2
    $second = Invoke-ReleaseGit @('rev-parse', 'HEAD')
    if ((Invoke-ReleaseGit @('show', "${second}:VERSION")) -cne '0.2.0-alpha.3') {
        throw 'A subsequent merge reused a version that had no tag yet.'
    }
    & $commitScript -PullRequest 1
    if ((Invoke-ReleaseGit @('rev-parse', 'HEAD')) -cne $second -or
        (Get-Content -LiteralPath $env:GITHUB_OUTPUT -Tail 2)[0] -cne "commit=$first") {
        throw 'A retry did not reuse the earlier committed version.'
    }
    $state.Reject = $true
    try {
        & $commitScript -PullRequest 3
        throw 'Unexpectedly accepted a rejected write.'
    } catch {
        if ($_.Exception.Message -notmatch 'GitHub rejected the VERSION commit') { throw }
    }
    if ((Invoke-ReleaseGit @('rev-parse', 'HEAD')) -cne $second) { throw 'A rejected write changed master.' }
    Write-Output 'Version allocation, concurrent merge, rerun, and rejected commit fixtures passed.'
} finally {
    Pop-Location
    $env:GH_REPO = $previousRepository
    $env:GITHUB_OUTPUT = $previousOutput
}
