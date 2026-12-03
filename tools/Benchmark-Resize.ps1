[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Sample,
    [int]$Steps = 12
)

$ErrorActionPreference = 'Stop'
& python (Join-Path $PSScriptRoot 'benchmark_resize.py') --sample $Sample --steps $Steps
exit $LASTEXITCODE
