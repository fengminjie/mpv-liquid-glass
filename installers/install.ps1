[CmdletBinding()]
param(
    [string]$Target = (Join-Path $env:APPDATA 'mpv'),
    [string]$Extras = 'all',
    [switch]$IncludePresets,
    [string]$StateDir = (Join-Path $env:LOCALAPPDATA 'mpv-liquid-glass'),
    [switch]$Force,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path $PSScriptRoot -Parent
$srcRoot = Join-Path $repoRoot 'src'
$extrasRoot = Join-Path $repoRoot 'extras'
$presetsRoot = Join-Path $repoRoot 'presets'

$targetRoot = [IO.Path]::GetFullPath($Target)
if (Test-Path -LiteralPath $targetRoot -PathType Leaf) {
    throw "Target must be a directory: $targetRoot"
}

$stateRoot = [IO.Path]::GetFullPath($StateDir)
$statePath = Join-Path $stateRoot 'install-state.json'

function Get-RelativePosixPath {
    param([string]$BaseDir, [string]$FullPath)
    $base = [IO.Path]::GetFullPath($BaseDir).TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
    $full = [IO.Path]::GetFullPath($FullPath)
    if (-not $full.StartsWith($base, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Path '$FullPath' is outside base directory '$BaseDir'"
    }
    return $full.Substring($base.Length).Replace('\', '/')
}

# Collect source -> relative destination path mappings
$payload = @()
foreach ($file in Get-ChildItem -LiteralPath $srcRoot -Recurse -File) {
    $rel = Get-RelativePosixPath -BaseDir $srcRoot -FullPath $file.FullName
    $payload += [pscustomobject]@{ source = $file.FullName; path = $rel }
}

# Resolve companion plugins in extras/
$availableExtras = @()
if (Test-Path -LiteralPath $extrasRoot -PathType Container) {
    $availableExtras = @(Get-ChildItem -LiteralPath $extrasRoot -Directory | Select-Object -ExpandProperty Name)
}

$selectedExtras = @()
$trimmedExtras = if ($null -eq $Extras) { '' } else { $Extras.Trim() }
if ($trimmedExtras -eq '' -or $trimmedExtras.Equals('none', [StringComparison]::OrdinalIgnoreCase)) {
    $selectedExtras = @()
} elseif ($trimmedExtras.Equals('all', [StringComparison]::OrdinalIgnoreCase)) {
    $selectedExtras = $availableExtras
} else {
    foreach ($part in ($trimmedExtras -split ',')) {
        $name = $part.Trim()
        if ($name -eq '') { continue }
        if ($availableExtras -notcontains $name) {
            throw "Unknown extra plugin '$name'. Available: $($availableExtras -join ', ')"
        }
        $selectedExtras += $name
    }
}

foreach ($plugin in $selectedExtras) {
    $pluginDir = Join-Path $extrasRoot $plugin
    foreach ($file in Get-ChildItem -LiteralPath $pluginDir -Recurse -File) {
        $subRel = Get-RelativePosixPath -BaseDir $pluginDir -FullPath $file.FullName
        $payload += [pscustomobject]@{
            source = $file.FullName
            path   = "scripts/$plugin/$subRel"
        }
    }
}

# Optional presets
if ($IncludePresets -and (Test-Path -LiteralPath $presetsRoot -PathType Container)) {
    foreach ($file in Get-ChildItem -LiteralPath $presetsRoot -Recurse -File) {
        if ($file.Name -eq 'README.md') { continue }
        $rel = Get-RelativePosixPath -BaseDir $presetsRoot -FullPath $file.FullName
        $payload += [pscustomobject]@{ source = $file.FullName; path = $rel }
    }
}

# Load prior managed hashes for drift protection
$expected = @{}
if (Test-Path -LiteralPath $statePath -PathType Leaf) {
    $previous = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
    if ($previous.target -eq $targetRoot) {
        foreach ($item in $previous.files) {
            $expected[$item.path] = $item.afterSha256
        }
    }
}

$changes = @()
$allManaged = @()
foreach ($entry in $payload) {
    $destination = [IO.Path]::GetFullPath((Join-Path $targetRoot $entry.path))
    $prefix = $targetRoot.TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
    if (-not $destination.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Target path escapes installation directory: $($entry.path)"
    }
    $afterHash = (Get-FileHash -LiteralPath $entry.source -Algorithm SHA256).Hash
    $allManaged += [pscustomobject]@{ path = $entry.path; afterSha256 = $afterHash }

    $exists = Test-Path -LiteralPath $destination -PathType Leaf
    $beforeHash = if ($exists) { (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash } else { $null }
    if ($beforeHash -eq $afterHash) { continue }

    if ($exists) {
        if ($expected.ContainsKey($entry.path)) {
            if ($beforeHash -ne $expected[$entry.path] -and -not $Force) {
                throw "Target file changed since last install: $($entry.path). Preserve local edits or pass -Force to back up and overwrite."
            }
        } elseif (-not $Force) {
            throw "Unmanaged target file already exists: $($entry.path). Pass -Force to back up and overwrite."
        }
    }

    $changes += [pscustomobject]@{
        source       = $entry.source
        path         = $entry.path
        existed      = $exists
        beforeSha256 = $beforeHash
        afterSha256  = $afterHash
    }
}

if ($changes.Count -eq 0) {
    Write-Output 'Already up to date. No files changed.'
    return
}

$changes | Select-Object path, existed | Format-Table -AutoSize
if (-not $Apply) {
    Write-Output 'Preview only. Re-run with -Apply to install with a verified backup.'
    return
}

$backupRoot = Join-Path $stateRoot ('backups\install-' + (Get-Date -Format 'yyyyMMdd-HHmmssfff'))
New-Item -ItemType Directory -Path $backupRoot -Force | Out-Null

$manifest = [ordered]@{
    target  = $targetRoot
    created = (Get-Date).ToString('o')
    files   = @($changes | Select-Object path, existed, beforeSha256, afterSha256)
}

foreach ($item in $changes) {
    if (-not $item.existed) { continue }
    $backupFile = Join-Path $backupRoot ('files/' + $item.path)
    New-Item -ItemType Directory -Path (Split-Path $backupFile -Parent) -Force | Out-Null
    Copy-Item -LiteralPath (Join-Path $targetRoot $item.path) -Destination $backupFile
    if ((Get-FileHash -LiteralPath $backupFile -Algorithm SHA256).Hash -ne $item.beforeSha256) {
        throw "Backup verification failed: $($item.path)"
    }
}
[IO.File]::WriteAllText((Join-Path $backupRoot 'manifest.json'), ($manifest | ConvertTo-Json -Depth 6), [Text.UTF8Encoding]::new($false))

$written = @()
try {
    foreach ($item in $changes) {
        $destination = Join-Path $targetRoot $item.path
        New-Item -ItemType Directory -Path (Split-Path $destination -Parent) -Force | Out-Null
        $written += $item
        Copy-Item -LiteralPath $item.source -Destination $destination -Force
        if ((Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash -ne $item.afterSha256) {
            throw "Install verification failed: $($item.path)"
        }
    }
} catch {
    foreach ($item in $written) {
        $destination = Join-Path $targetRoot $item.path
        if ($item.existed) {
            Copy-Item -LiteralPath (Join-Path $backupRoot ('files/' + $item.path)) -Destination $destination -Force
        } elseif (Test-Path -LiteralPath $destination) {
            Remove-Item -LiteralPath $destination -Force
        }
    }
    throw
}

$stateRecord = [ordered]@{
    target  = $targetRoot
    updated = (Get-Date).ToString('o')
    backup  = $backupRoot
    files   = @($allManaged)
}
New-Item -ItemType Directory -Path $stateRoot -Force | Out-Null
[IO.File]::WriteAllText($statePath, ($stateRecord | ConvertTo-Json -Depth 6), [Text.UTF8Encoding]::new($false))

Write-Output "Installed $($changes.Count) file(s) to $targetRoot."
Write-Output "Backup: $backupRoot"
Write-Output 'Restart mpv to load the updated scripts.'
