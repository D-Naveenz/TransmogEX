$ReleaseVersionPattern = '^(?<base>(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*))(?:-alpha\.(?<alpha>[1-9][0-9]*))?$'

function Invoke-ReleaseGit([string[]] $Arguments) {
    $result = & git @Arguments
    if ($LASTEXITCODE -ne 0) { throw "git $($Arguments -join ' ') failed (exit $LASTEXITCODE)." }
    $result
}
