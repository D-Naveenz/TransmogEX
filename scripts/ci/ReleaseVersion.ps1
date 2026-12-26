$ReleaseVersionPattern = '^(?<base>(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*))(?:-alpha\.(?<alpha>[1-9][0-9]*))?$'

function Invoke-ReleaseGit([string[]] $Arguments) {
    $result = & git @Arguments
    if ($LASTEXITCODE -ne 0) { throw "git $($Arguments -join ' ') failed (exit $LASTEXITCODE)." }
    $result
}

function Get-NextPrereleaseVersion([string] $Current, [string[]] $Tags) {
    $parsed = [regex]::Match($Current, $ReleaseVersionPattern)
    if (!$parsed.Success) { throw "Invalid committed version: $Current" }
    $base = $parsed.Groups['base'].Value
    $alpha = if ($parsed.Groups['alpha'].Success) { [long] $parsed.Groups['alpha'].Value } else { 0L }
    $series = '^' + [regex]::Escape($base) + '-alpha\.([1-9][0-9]*)$'
    foreach ($tag in $Tags) {
        $candidate = [regex]::Match($tag, $series)
        if ($candidate.Success) { $alpha = [Math]::Max($alpha, [long] $candidate.Groups[1].Value) }
    }
    if ($alpha -ge [uint32]::MaxValue) { throw "The alpha number for $base exceeds RED4ext's version field." }
    "$base-alpha.$($alpha + 1)"
}

function Find-ReleaseVersionCommit([int] $PullRequest, [string] $MergeCommit, [string] $Head) {
    $recorded = @(Invoke-ReleaseGit @(
        'log', '--full-history', '--first-parent', '--format=%H', '--all-match',
        "--grep=^TransmogEX-Release-PR: $PullRequest`$", "--grep=^TransmogEX-Release-Merge: $MergeCommit`$",
        $Head, '--', 'VERSION'
    ))
    if ($recorded.Count -gt 1) { throw "Multiple version commits exist for PR #$PullRequest." }
    if ($recorded.Count -eq 1) { return $recorded[0] }
}
