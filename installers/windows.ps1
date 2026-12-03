<#
.SYNOPSIS
    One-line Windows installer and updater for mpv-liquid-glass (uosc-style).
.EXAMPLE
    irm https://raw.githubusercontent.com/fengminjie/mpv-liquid-glass/main/installers/windows.ps1 | iex
#>
[CmdletBinding()]
param(
    [string]$Repo = $(if ($env:MPV_LIQUID_GLASS_REPO) { $env:MPV_LIQUID_GLASS_REPO } else { 'fengminjie/mpv-liquid-glass' }),
    [string]$Tag = 'latest',
    [string]$Target = '',
    [string]$Extras = 'all',
    [switch]$IncludePresets,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Test-MpvInstalled {
    if (Get-Command mpv -ErrorAction SilentlyContinue) { return $true }
    foreach ($candidate in @(
        (Join-Path (Get-Location) 'mpv.exe'),
        'C:\Program Files\MPV Player\mpv.exe',
        'C:\Program Files (x86)\MPV Player\mpv.exe',
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\mpv.exe')
    )) {
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) { return $true }
    }
    return $false
}

Write-Host '==> mpv-liquid-glass Windows Installer' -ForegroundColor Cyan

# 1. Check mpv availability and offer winget installation if missing
if (-not (Test-MpvInstalled)) {
    Write-Host 'mpv was not detected on this machine.' -ForegroundColor Yellow
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        $answer = 'N'
        if ([Environment]::UserInteractive) {
            try { $answer = Read-Host 'Install mpv (shinchiro.mpv) automatically via winget? [Y/n]' } catch { $answer = 'N' }
        }
        if ($answer -eq '' -or $answer -match '^[Yy]') {
            Write-Host 'Installing mpv via winget (shinchiro.mpv)...' -ForegroundColor Cyan
            winget install -e --id shinchiro.mpv --accept-source-agreements --accept-package-agreements
        } else {
            Write-Host 'Tip: Install mpv later with: winget install -e --id shinchiro.mpv' -ForegroundColor DarkGray
        }
    } else {
        Write-Host 'Please install an mpv build with vo=gpu-next support: https://mpv.io/installation/' -ForegroundColor Yellow
    }
}

# 2. Auto-detect target directory (uosc convention: local portable_config takes precedence)
if (-not $Target) {
    $cwd = (Get-Location).Path
    $portableDir = Join-Path $cwd 'portable_config'
    if ((Test-Path -LiteralPath $portableDir -PathType Container) -or (Test-Path -LiteralPath (Join-Path $cwd 'mpv.exe') -PathType Leaf)) {
        $Target = $portableDir
    } else {
        $Target = Join-Path $env:APPDATA 'mpv'
    }
}
$targetFull = [IO.Path]::GetFullPath($Target)
Write-Host "Target mpv config directory: $targetFull" -ForegroundColor Gray

# Auto-include presets on a fresh configuration with no existing mpv.conf
$hasExistingConf = Test-Path -LiteralPath (Join-Path $targetFull 'mpv.conf') -PathType Leaf
$usePresets = $IncludePresets.IsPresent -or (-not $hasExistingConf)

if ($Repo -like '*<OWNER>*') {
    throw 'Repository placeholder <OWNER>/mpv-liquid-glass is not configured yet. Set $env:MPV_LIQUID_GLASS_REPO or pass -Repo "<owner>/<repo>".'
}

# 3. Resolve release assets from GitHub API
$apiUrl = if ($Tag -eq 'latest') {
    "https://api.github.com/repos/$Repo/releases/latest"
} else {
    "https://api.github.com/repos/$Repo/releases/tags/$Tag"
}
$headers = @{ 'User-Agent' = 'mpv-liquid-glass-installer' }
Write-Host "Fetching release metadata from $apiUrl ..." -ForegroundColor Gray
$release = Invoke-RestMethod -Uri $apiUrl -Headers $headers
$zipAsset = $release.assets | Where-Object { $_.name -like 'mpv-liquid-glass-*-install.zip' } | Select-Object -First 1
if (-not $zipAsset) {
    throw "No installer ZIP asset found in release $($release.tag_name)."
}
$shaAsset = $release.assets | Where-Object { $_.name -eq ($zipAsset.name + '.sha256') } | Select-Object -First 1

$tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('mpv-liquid-glass-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null

try {
    $zipPath = Join-Path $tempRoot $zipAsset.name
    $extractDir = Join-Path $tempRoot 'package'
    Write-Host "Downloading $($zipAsset.name) ..." -ForegroundColor Cyan
    Invoke-WebRequest -Uri $zipAsset.browser_download_url -OutFile $zipPath -Headers $headers

    if ($shaAsset) {
        $shaText = (Invoke-RestMethod -Uri $shaAsset.browser_download_url -Headers $headers).Trim()
        $expectedHash = ($shaText -split '\s+')[0].ToLowerInvariant()
        $actualHash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actualHash -ne $expectedHash) {
            throw "SHA-256 checksum mismatch for $($zipAsset.name)! Expected $expectedHash, got $actualHash."
        }
        Write-Host 'SHA-256 checksum verified.' -ForegroundColor Green
    }

    Expand-Archive -LiteralPath $zipPath -DestinationPath $extractDir -Force

    # 4. Delegate to bundled verified installer (preserves backups, SHA-256 tracking & rollback)
    $installerScript = Join-Path $extractDir 'installers\install.ps1'
    $installArgs = @{
        Target = $targetFull
        Extras = $Extras
        Apply  = $true
    }
    if ($usePresets) { $installArgs.IncludePresets = $true }
    if ($Force) { $installArgs.Force = $true }

    & $installerScript @installArgs

    if (-not $usePresets) {
        Write-Host ''
        Write-Host 'Existing mpv.conf was preserved. Make sure it includes:' -ForegroundColor Yellow
        Write-Host '  osc=no'
        Write-Host '  vo=gpu-next'
        Write-Host '  border=yes'
        Write-Host '  title-bar=no'
    }
    Write-Host ''
    Write-Host "Installed mpv-liquid-glass ($($release.tag_name)) successfully! Restart mpv to enjoy." -ForegroundColor Green
} finally {
    if (Test-Path -LiteralPath $tempRoot) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
