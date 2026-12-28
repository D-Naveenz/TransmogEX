#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false

$bindings = Join-Path $PSScriptRoot '../../vendor/red4ext-rs'
$sdk = Join-Path $bindings 'deps/RED4ext.SDK'
$patch = Join-Path $PSScriptRoot '../patches/red4ext-rs-vm.patch'
$revision = 'f9b8e142ef2c151025190fa0ab8210f3d94429bc'

# The fork's published gitlink predates 2.51. Use the same SDK in local builds and CI.
git -C $sdk cat-file -e "$revision^{commit}" 2>$null
if ($LASTEXITCODE -ne 0) {
    git -C $sdk fetch --no-tags origin $revision
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
if ((git -C $sdk rev-parse HEAD) -ne $revision) {
    git -C $sdk checkout --detach $revision
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

git -C $bindings apply --reverse --check $patch 2>$null
if ($LASTEXITCODE -ne 0) {
    git -C $bindings apply $patch
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
