[CmdletBinding()]
param(
    [string]$Sample = $(if ($env:MPV_SAMPLE_VIDEO) { $env:MPV_SAMPLE_VIDEO } else { '' }),
    [string]$Size = '1280x720',
    [string]$Scenario = 'tests/unified_panel.lua',
    [int]$Timeout = 60
)

$ErrorActionPreference = 'Stop'
if (-not $Sample) {
    throw 'Pass -Sample <path-to-video> or set $env:MPV_SAMPLE_VIDEO.'
}

$repoRoot = Split-Path $PSScriptRoot -Parent
Push-Location $repoRoot
try {
    & python (Join-Path $PSScriptRoot 'verify_ui.py') `
        --size $Size `
        --sample $Sample `
        --scenario $Scenario `
        --timeout $Timeout
    exit $LASTEXITCODE
} finally {
    Pop-Location
}
