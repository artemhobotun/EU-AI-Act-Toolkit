<#
.SYNOPSIS
Builds the downloadable EU AI Act SME Starter Pack ZIP archive on Windows.

.DESCRIPTION
PowerShell equivalent of .github/tools/scripts/build-starter-pack.sh.
Verifies required source paths, stages them preserving the repository directory
structure, and packages them into dist/eu-ai-act-sme-starter-pack.zip using
Compress-Archive.
#>

[CmdletBinding()]
param(
    [string]$OutputName = "eu-ai-act-sme-starter-pack.zip"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$RootDir = (Resolve-Path (Join-Path $PSScriptRoot "../../..")).Path
$DistDir = Join-Path $RootDir "dist"
$ZipPath = Join-Path $DistDir $OutputName

$RequiredPaths = @(
    "toolkit/starter-pack",
    "toolkit/templates",
    "toolkit/checklists",
    "README.md",
    "docs/DISCLAIMER.md",
    "docs/guide/10-source-notes.md",
    "docs/guide/16-what-to-escalate-for-legal-review.md",
    "docs/guide/17-downloadable-toolkit-pack.md"
)

$MissingPaths = @()
foreach ($RelPath in $RequiredPaths) {
    $FullPath = Join-Path $RootDir $RelPath
    if (-not (Test-Path -Path $FullPath)) {
        $MissingPaths += $RelPath
    }
}

if ($MissingPaths.Count -gt 0) {
    Write-Error ("Missing required starter-pack path(s): " + ($MissingPaths -join ", "))
    exit 1
}

if (-not (Test-Path -Path $DistDir)) {
    New-Item -ItemType Directory -Path $DistDir -Force | Out-Null
}

if (Test-Path -Path $ZipPath) {
    Remove-Item -Path $ZipPath -Force
}

$StageDir = Join-Path ([System.IO.Path]::GetTempPath()) ("eu-ai-act-starter-pack-" + [System.Guid]::NewGuid().ToString("N"))

try {
    New-Item -ItemType Directory -Path $StageDir -Force | Out-Null

    foreach ($RelPath in $RequiredPaths) {
        $SourcePath = Join-Path $RootDir $RelPath
        $TargetPath = Join-Path $StageDir $RelPath
        $TargetParent = Split-Path -Path $TargetPath -Parent

        if (-not (Test-Path -Path $TargetParent)) {
            New-Item -ItemType Directory -Path $TargetParent -Force | Out-Null
        }

        if (Test-Path -Path $SourcePath -PathType Container) {
            Copy-Item -Path $SourcePath -Destination $TargetPath -Recurse -Force
        } else {
            Copy-Item -Path $SourcePath -Destination $TargetPath -Force
        }
    }

    Compress-Archive -Path (Join-Path $StageDir "*") -DestinationPath $ZipPath -CompressionLevel Optimal -Force

    if (-not (Test-Path -Path $ZipPath)) {
        Write-Error "Failed to create starter pack ZIP at $ZipPath"
        exit 1
    }

    $ArchiveInfo = Get-Item -Path $ZipPath
    $SizeKB = [math]::Round($ArchiveInfo.Length / 1KB, 2)
    Write-Host "Starter pack ZIP created: $ZipPath ($SizeKB KB)"
}
finally {
    if (Test-Path -Path $StageDir) {
        Remove-Item -Path $StageDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
