#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$fixture = Join-Path $repo "out/release-test-$([guid]::NewGuid().ToString('N'))"
$resolve = Join-Path $repo 'infrastructure/ci/Resolve-ReleaseVersion.ps1'
. (Join-Path $repo 'infrastructure/ci/ReleaseVersion.ps1')

$state = @{ Pulls = @{} }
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
    if ($args[0] -cne 'api') { throw "Unexpected GitHub call: $args" }
    if ($args[1] -match '^repos/.+/pulls/(\d+)$') {
        $pull = $state.Pulls[[int] $Matches[1]]
        @{
            merged = $pull.Merged
            merge_commit_sha = $pull.Commit
            base = @{ ref = $pull.Branch; repo = @{ full_name = $env:GH_REPO } }
        } | ConvertTo-Json -Depth 4
    } elseif ($args[1] -ceq '--paginate' -and $args[2] -match '/pulls/(\d+)/files\?') {
        $state.Pulls[[int] $Matches[1]].Files
    } else {
        throw "Unexpected GitHub call: $args"
    }
}

function Assert-Rejected([int] $Pull, [string] $Expected) {
    try {
        & $resolve -PullRequest $Pull
        throw "Unexpectedly accepted PR #$Pull."
    } catch {
        if ($_.Exception.Message -notmatch $Expected) { throw }
    }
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
    Set-Content -LiteralPath VERSION -Value '0.3.0'
    Invoke-ReleaseGit @('add', 'VERSION')
    Invoke-ReleaseGit @('commit', '-qm', 'Initial version')
    $seed = Invoke-ReleaseGit @('rev-parse', 'HEAD')

    Set-Content -LiteralPath VERSION -Value '0.3.0-alpha.1'
    Invoke-ReleaseGit @('commit', '-qam', 'Merge PR #2')
    $release = Invoke-ReleaseGit @('rev-parse', 'HEAD')
    Invoke-ReleaseGit @('commit', '-q', '--allow-empty', '-m', 'An unrelated PR merges')
    $head = Invoke-ReleaseGit @('rev-parse', 'HEAD')
    $state.Pulls[1] = @{ Merged = $true; Branch = 'master'; Commit = $seed; Files = @('VERSION') }
    $state.Pulls[2] = @{ Merged = $true; Branch = 'master'; Commit = $release; Files = @('CHANGELOG.md', 'VERSION') }
    $state.Pulls[3] = @{ Merged = $true; Branch = 'master'; Commit = $head; Files = @('README.md') }
    $state.Pulls[4] = @{ Merged = $false; Branch = 'master'; Commit = $head; Files = @('VERSION') }
    $state.Pulls[5] = @{ Merged = $true; Branch = 'development'; Commit = $head; Files = @('VERSION') }
    $state.Pulls[6] = @{ Merged = $true; Branch = 'master'; Commit = ('0' * 39 + '1'); Files = @('VERSION') }

    Assert-Rejected 1 'must set VERSION to an alpha'
    Assert-Rejected 3 'did not update VERSION'
    Assert-Rejected 4 'must be merged'
    Assert-Rejected 5 'must be merged'
    Assert-Rejected 6 'merge-base --is-ancestor'
    foreach ($attempt in 1..2) {
        & $resolve -PullRequest 2
        $outputs = Get-Content -LiteralPath $env:GITHUB_OUTPUT -Tail 2
        if ($outputs[0] -cne "commit=$release" -or $outputs[1] -cne 'version=0.3.0-alpha.1' -or
            (Invoke-ReleaseGit @('rev-parse', 'HEAD')) -cne $head) {
            throw 'The resolver did not reuse the original merge commit or changed master.'
        }
    }
    Write-Output 'Merged version, unchanged master, retry, and invalid PR fixtures passed.'
} finally {
    Pop-Location
    $env:GH_REPO = $previousRepository
    $env:GITHUB_OUTPUT = $previousOutput
}
