<#
.SYNOPSIS
Runs local quality and structural validation checks for EU-AI-Act-Toolkit on Windows.

.DESCRIPTION
PowerShell companion to .github/tools/scripts/check-toolkit-quality.sh for Windows
contributors. Validates required repository files, parses JSON schemas and sample
documents, verifies HTML/asset link references, and checks SQLite schema syntax
when sqlite3 is available.
#>

[CmdletBinding()]
param(
    [switch]$Strict
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$RootDir = (Resolve-Path (Join-Path $PSScriptRoot "../../..")).Path
$Script:PassCount = 0
$Script:FailCount = 0
$Script:WarnCount = 0

function Write-Pass {
    param([string]$Message)
    $Script:PassCount++
    Write-Host "PASS: $Message" -ForegroundColor Green
}

function Write-Fail {
    param([string]$Message)
    $Script:FailCount++
    Write-Host "FAIL: $Message" -ForegroundColor Red
}

function Write-Warn {
    param([string]$Message)
    $Script:WarnCount++
    Write-Host "WARN: $Message" -ForegroundColor Yellow
}

function Test-RequiredFiles {
    $RequiredListPath = Join-Path $PSScriptRoot "required-toolkit-files.txt"
    if (-not (Test-Path -Path $RequiredListPath)) {
        Write-Fail "Required files manifest missing: $RequiredListPath"
        return
    }

    $Lines = Get-Content -Path $RequiredListPath | Where-Object {
        $Trimmed = $_.Trim()
        $Trimmed -ne "" -and -not $Trimmed.StartsWith("#")
    }

    $Missing = 0
    foreach ($RelPath in $Lines) {
        $FullPath = Join-Path $RootDir $RelPath.Trim()
        if (-not (Test-Path -Path $FullPath)) {
            Write-Fail "Missing required file: $RelPath"
            $Missing++
        }
    }

    if ($Missing -eq 0) {
        Write-Pass "All $($Lines.Count) required toolkit files are present"
    }
}

function Test-JsonSchemasAndSamples {
    $SchemasDir = Join-Path $RootDir ".github/tools/schemas"
    if (-not (Test-Path -Path $SchemasDir)) {
        Write-Fail "Schemas directory missing: $SchemasDir"
        return
    }

    $JsonFiles = Get-ChildItem -Path $SchemasDir -Filter "*.json" -Recurse -File
    $Invalid = 0

    foreach ($File in $JsonFiles) {
        try {
            $null = Get-Content -Path $File.FullName -Raw | ConvertFrom-Json
        }
        catch {
            Write-Fail "Invalid JSON in $($File.FullName): $($_.Exception.Message)"
            $Invalid++
        }
    }

    if ($Invalid -eq 0) {
        Write-Pass "Parsed $($JsonFiles.Count) JSON schema and sample files cleanly"
    }
}

function Test-HygieneRules {
    $ForbiddenDirs = @("checklists", "templates", "examples", "sector-packs", "starter-pack", "vendor-pack")
    foreach ($DirName in $ForbiddenDirs) {
        $StrayPath = Join-Path $RootDir $DirName
        if (Test-Path -Path $StrayPath) {
            Write-Fail "Stray root directory found (should live under toolkit/): $DirName"
        }
    }
    Write-Pass "No stray toolkit directories at repository root"

    $DistDir = Join-Path $RootDir "dist"
    if (Test-Path -Path $DistDir) {
        $CommittedZips = git -C $RootDir ls-files "dist/*.zip"
        if ($CommittedZips) {
            Write-Fail "Committed ZIP archive found under dist/: $CommittedZips"
        } else {
            Write-Pass "No committed ZIP archives under dist/"
        }
    } else {
        Write-Pass "No committed ZIP archives under dist/"
    }
}

function Test-DatabaseScripts {
    $SchemaPath = Join-Path $RootDir ".github/project/database/evidence-pack-schema.sql"
    $ViewsPath = Join-Path $RootDir ".github/project/database/queries-and-views.sql"

    foreach ($SqlFile in @($SchemaPath, $ViewsPath)) {
        if (-not (Test-Path -Path $SqlFile)) {
            Write-Fail "Missing SQL file: $SqlFile"
            return
        }
    }

    $SqliteCmd = Get-Command sqlite3 -ErrorAction SilentlyContinue
    if ($null -eq $SqliteCmd) {
        Write-Warn "sqlite3 CLI not found; skipping live SQLite execution check"
        return
    }

    $CombinedSql = (Get-Content -Path $SchemaPath -Raw) + "`n" + (Get-Content -Path $ViewsPath -Raw)
    $CombinedSql | & $SqliteCmd.Source ":memory:"
    if ($LASTEXITCODE -eq 0) {
        Write-Pass "SQLite schema and audit views executed cleanly in memory"
    } else {
        Write-Fail "SQLite execution failed with exit code $LASTEXITCODE"
    }
}

function Test-NodeTooling {
    $NodeCmd = Get-Command node -ErrorAction SilentlyContinue
    if ($null -eq $NodeCmd) {
        Write-Warn "node CLI not found; skipping JS front-matter and link checks"
        return
    }

    & $NodeCmd.Source (Join-Path $PSScriptRoot "validate-frontmatter.js")
    if ($LASTEXITCODE -ne 0) {
        Write-Fail "Front-matter validation failed"
    } else {
        Write-Pass "Front-matter validation passed"
    }

    & $NodeCmd.Source (Join-Path $PSScriptRoot "check-links.js")
    if ($LASTEXITCODE -ne 0) {
        Write-Fail "Internal HTML link check failed"
    } else {
        Write-Pass "Internal HTML link check passed"
    }
}

Write-Host "Running EU-AI-Act-Toolkit Windows validation..." -ForegroundColor Cyan
Test-RequiredFiles
Test-JsonSchemasAndSamples
Test-HygieneRules
Test-DatabaseScripts
Test-NodeTooling

Write-Host ""
Write-Host "Summary: $Script:PassCount passed, $Script:FailCount failed, $Script:WarnCount warning(s)."
if ($Script:FailCount -gt 0 -or ($Strict -and $Script:WarnCount -gt 0)) {
    exit 1
}
exit 0
