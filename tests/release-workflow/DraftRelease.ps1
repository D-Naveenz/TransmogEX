#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$fixture = Join-Path $repo "out/draft-test-$([guid]::NewGuid().ToString('N'))"
$assets = Join-Path $fixture 'assets'
$uploads = Join-Path $fixture 'uploads'
$version = '0.2.0-alpha.2'
$commit = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
$zipName = "TransmogEX-$version.zip"
$checksumName = "TransmogEX-$version.sha256"
$archivePath = Join-Path $assets $zipName
$checksumPath = Join-Path $assets $checksumName
$state = @{ Tag = ''; Created = $false; FailChecksum = $true }
New-Item -ItemType Directory -Force -Path $assets, $uploads | Out-Null

function git {
    $global:LASTEXITCODE = 0
    switch ($args[0]) {
        'fetch' { return }
        'merge-base' { return }
        'show' { return $version }
        'tag' { if ($state.Tag) { return $version } }
        'rev-parse' { return $state.Tag }
        default { throw "Unexpected git call: $args" }
    }
}

function gh {
    $global:LASTEXITCODE = 0
    switch ("$($args[0])/$($args[1])") {
        'api/--method' {
            if ($state.Tag -or $args[-1] -cne "sha=$commit") { throw 'Unexpected tag creation.' }
            $state.Tag = $commit
        }
        'api/--paginate' {
            if ($state.Created) {
                @{ draft = $true; assets = @(Get-ChildItem -LiteralPath $uploads -File | Select-Object Name) } |
                    ConvertTo-Json -Depth 3
            }
        }
        'release/create' {
            if ($state.Created -or $state.Tag -cne $commit -or '--draft' -cnotin $args) { throw 'Unexpected draft creation.' }
            $state.Created = $true
        }
        'release/upload' {
            $file = Split-Path -Leaf $args[3]
            if (!$state.Created -or (Test-Path -LiteralPath (Join-Path $uploads $file))) { throw 'Unexpected asset replacement.' }
            if ($file -ceq $checksumName -and $state.FailChecksum) {
                $global:LASTEXITCODE = 1
                return
            }
            Copy-Item -LiteralPath $args[3] -Destination $uploads
        }
        'release/download' {
            Copy-Item -LiteralPath (Join-Path $uploads $args[4]) -Destination $args[6]
        }
        default { throw "Unexpected GitHub call: $args" }
    }
}

$draft = Join-Path $repo 'infrastructure/ci/New-DraftRelease.ps1'
Set-Content -LiteralPath $archivePath -Value 'Original ZIP bytes'
Set-Content -LiteralPath $checksumPath -Value 'Incorrect checksum'
try {
    & $draft -Version $version -Commit $commit -Assets $assets
    throw 'A corrupt package reached GitHub.'
} catch {
    if ($_.Exception.Message -notmatch 'Checksum mismatch') { throw }
}
if ($state.Tag) { throw 'The checksum failure created a tag.' }

$originalHash = (Get-FileHash -LiteralPath $archivePath).Hash.ToLowerInvariant()
Set-Content -LiteralPath $checksumPath -Value "$originalHash  $zipName"
try {
    & $draft -Version $version -Commit $commit -Assets $assets
    throw 'Simulated upload failure was ignored.'
} catch {
    if ($_.Exception.Message -notmatch 'gh release upload') { throw }
}

$state.FailChecksum = $false
Set-Content -LiteralPath $archivePath -Value 'Different ZIP bytes on rerun'
$newHash = (Get-FileHash -LiteralPath $archivePath).Hash.ToLowerInvariant()
Set-Content -LiteralPath $checksumPath -Value "$newHash  $zipName"
& $draft -Version $version -Commit $commit -Assets $assets
& $draft -Version $version -Commit $commit -Assets $assets
if ((Get-Content -LiteralPath (Join-Path $uploads $checksumName)) -cne "$originalHash  $zipName" -or
    (Get-FileHash -LiteralPath (Join-Path $uploads $zipName)).Hash.ToLowerInvariant() -cne $originalHash) {
    throw 'The rerun did not preserve the original ZIP and its matching checksum.'
}
$state.Tag = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
try {
    & $draft -Version $version -Commit $commit -Assets $assets
    throw 'Unexpectedly accepted a tag for another commit.'
} catch {
    if ($_.Exception.Message -notmatch 'points to a different commit') { throw }
}
Write-Output 'Checksum gate, tag ownership, and partial draft retry fixtures passed.'
