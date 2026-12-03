[CmdletBinding()]
param(
    [string]$Backup,
    [string]$StateDir = (Join-Path $env:LOCALAPPDATA 'mpv-liquid-glass'),
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

$stateRoot = [IO.Path]::GetFullPath($StateDir)
$statePath = Join-Path $stateRoot 'install-state.json'

if (-not $Backup) {
    if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) {
        throw "No -Backup path supplied and no install state found at $statePath"
    }
    $state = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
    $Backup = $state.backup
}

if (-not $Backup -or -not (Test-Path -LiteralPath $Backup -PathType Container)) {
    throw "Backup directory not found: $Backup"
}

$manifest = Get-Content -LiteralPath (Join-Path $Backup 'manifest.json') -Raw | ConvertFrom-Json
$targetRoot = [IO.Path]::GetFullPath($manifest.target)
$prefix = $targetRoot.TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar

foreach ($item in $manifest.files) {
    $destination = [IO.Path]::GetFullPath((Join-Path $targetRoot $item.path))
    if (-not $destination.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Invalid restore target path: $($item.path)"
    }
    if (-not (Test-Path -LiteralPath $destination -PathType Leaf)) {
        if (-not $Force) { throw "Installed file is missing: $($item.path)" }
    } elseif ((Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash -ne $item.afterSha256) {
        if (-not $Force) {
            throw "File changed after installation: $($item.path). Pass -Force to restore anyway."
        }
    }
    if ($item.existed) {
        $source = Join-Path $Backup ('files/' + $item.path)
        if ((Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash -ne $item.beforeSha256) {
            throw "Invalid backup checksum: $($item.path)"
        }
    }
}

foreach ($item in $manifest.files) {
    $destination = Join-Path $targetRoot $item.path
    if ($item.existed) {
        New-Item -ItemType Directory -Path (Split-Path $destination -Parent) -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $Backup ('files/' + $item.path)) -Destination $destination -Force
    } elseif (Test-Path -LiteralPath $destination -PathType Leaf) {
        Remove-Item -LiteralPath $destination -Force
    }
}

Write-Output "Restored $($manifest.files.Count) file(s) from $Backup. Restart mpv."
