[CmdletBinding(SupportsShouldProcess)]
param([string]$Target = (Join-Path $env:LOCALAPPDATA 'VODKA'), [switch]$Uninstall)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath $Target).Path
if (-not (Test-Path -LiteralPath (Join-Path $root 'vise_core.dll') -PathType Leaf)) {
    throw 'Select the runner directory containing vise_core.dll.'
}
$files = (Get-Content -LiteralPath (Join-Path $PSScriptRoot 'mods.json') -Raw | ConvertFrom-Json).files
if (-not $Uninstall) {
    foreach ($dep in 'ui_kit','vise_helpers','npc_director','vehicle_helpers','world_nav') {
        if (-not (Test-Path -LiteralPath (Join-Path $root "scripts/lib/$dep.luau"))) {
            throw "Missing VISE library $dep. Update the VISE runtime first."
        }
    }
}
foreach ($rel in $files) {
    if ($rel -cnotmatch '^scripts/(vimil|lib/vimil_[a-z_]+)\.luau$') { throw "Unexpected path $rel" }
    if (-not $Uninstall -and -not (Test-Path -LiteralPath (Join-Path $PSScriptRoot $rel) -PathType Leaf)) {
        throw "Package incomplete. Missing $rel"
    }
}
$backup = Join-Path $root ('VIMil-backups/' + [DateTime]::UtcNow.Ticks)
$action = if ($Uninstall) {'Remove VIMil, keeping the service record'} else {'Install VIMil, keeping other mods'}
if (-not $PSCmdlet.ShouldProcess($root,$action)) { return }
# Back up the old files before activating a new entry point.
foreach ($rel in $files) {
    $dst = Join-Path $root $rel
    if (Test-Path -LiteralPath $dst -PathType Leaf) {
        $old = Join-Path $backup $rel
        New-Item -ItemType Directory -Path (Split-Path -Parent $old) -Force | Out-Null
        Copy-Item -LiteralPath $dst -Destination $old
    }
}
if (-not $Uninstall) { [array]::Reverse($files) }
foreach ($rel in $files) {
    $dst = Join-Path $root $rel
    if ($Uninstall) {
        if (Test-Path -LiteralPath $dst -PathType Leaf) { Remove-Item -LiteralPath $dst }
    } else {
        $src = Join-Path $PSScriptRoot $rel
        Copy-Item -LiteralPath $src -Destination $dst -Force
        if ((Get-FileHash -LiteralPath $src).Hash -ne (Get-FileHash -LiteralPath $dst).Hash) { throw "Verification failed for $rel" }
    }
}
Write-Output "$action complete in $root"
if (Test-Path -LiteralPath $backup) { Write-Output "Backup in $backup" }
