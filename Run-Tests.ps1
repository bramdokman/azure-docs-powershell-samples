#!/usr/bin/env pwsh
#Requires -Version 7.0
#Requires -Modules @{ ModuleName="Pester"; ModuleVersion="5.3.0" }

<#
.SYNOPSIS
    Runs tests for Azure PowerShell samples with coverage reporting.

.DESCRIPTION
    This script executes Pester tests for the Azure PowerShell samples repository,
    including unit tests, integration tests, and edge case tests with code coverage reporting.

.PARAMETER TestType
    The type of tests to run: Unit, Integration, All (default: All)

.PARAMETER OutputFormat
    The output format for test results: NUnitXml, JUnitXml (default: NUnitXml)

.PARAMETER CodeCoverage
    Enable code coverage analysis (default: true)

.PARAMETER MinimumCoverage
    Minimum code coverage percentage required (default: 80)

.PARAMETER ExcludePath
    Paths to exclude from coverage analysis

.PARAMETER Verbose
    Show detailed test output

.EXAMPLE
    .\Run-Tests.ps1 -TestType All -CodeCoverage
    Runs all tests with code coverage reporting

.EXAMPLE
    .\Run-Tests.ps1 -TestType Unit -MinimumCoverage 85
    Runs unit tests requiring 85% minimum coverage

.EXAMPLE
    .\Run-Tests.ps1 -TestType Integration -OutputFormat JUnitXml
    Runs integration tests with JUnit XML output
#>

[CmdletBinding()]
param(
    [Parameter()]
    [ValidateSet('Unit', 'Integration', 'EdgeCase', 'All')]
    [string]$TestType = 'All',

    [Parameter()]
    [ValidateSet('NUnitXml', 'JUnitXml', 'None')]
    [string]$OutputFormat = 'NUnitXml',

    [Parameter()]
    [switch]$CodeCoverage = $true,

    [Parameter()]
    [ValidateRange(0, 100)]
    [int]$MinimumCoverage = 80,

    [Parameter()]
    [string[]]$ExcludePath = @(),

    [Parameter()]
    [switch]$PassThru
)

# Set error action preference
$ErrorActionPreference = 'Stop'

# Define paths
$RootPath = Split-Path -Parent $PSScriptRoot
$TestsPath = Join-Path $PSScriptRoot 'Tests'
$ResultsPath = Join-Path $TestsPath 'TestResults'
$CoveragePath = Join-Path $ResultsPath 'Coverage'

# Ensure Pester is installed
Write-Host "Checking Pester installation..." -ForegroundColor Cyan
$pesterModule = Get-Module -ListAvailable -Name Pester | Where-Object { $_.Version -ge '5.3.0' }
if (-not $pesterModule) {
    Write-Warning "Pester 5.3.0 or higher is not installed. Installing..."
    Install-Module -Name Pester -MinimumVersion 5.3.0 -Force -Scope CurrentUser
    Import-Module Pester -MinimumVersion 5.3.0
} else {
    Import-Module Pester -MinimumVersion 5.3.0
    Write-Host "✓ Pester $($pesterModule.Version) is installed" -ForegroundColor Green
}

# Create results directories
Write-Host "Creating test results directories..." -ForegroundColor Cyan
$directories = @($ResultsPath, $CoveragePath)
foreach ($dir in $directories) {
    if (-not (Test-Path $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        Write-Host "✓ Created: $dir" -ForegroundColor Green
    }
}

# Build test configuration
Write-Host "`nConfiguring test execution..." -ForegroundColor Cyan

$testPaths = @()
switch ($TestType) {
    'Unit' {
        $testPaths += Join-Path $TestsPath 'Unit\*.Tests.ps1'
        Write-Host "→ Running Unit Tests" -ForegroundColor Yellow
    }
    'Integration' {
        $testPaths += Join-Path $TestsPath 'Integration\*.Tests.ps1'
        Write-Host "→ Running Integration Tests" -ForegroundColor Yellow
    }
    'EdgeCase' {
        $testPaths += Join-Path $TestsPath 'Unit\EdgeCases.Tests.ps1'
        Write-Host "→ Running Edge Case Tests" -ForegroundColor Yellow
    }
    'All' {
        $testPaths += Join-Path $TestsPath 'Unit\*.Tests.ps1'
        $testPaths += Join-Path $TestsPath 'Integration\*.Tests.ps1'
        Write-Host "→ Running All Tests" -ForegroundColor Yellow
    }
}

# Configure Pester
$pesterConfig = [PesterConfiguration]::Default
$pesterConfig.Run.Path = $testPaths
$pesterConfig.Run.PassThru = $true
$pesterConfig.Filter.ExcludeTag = @('Manual', 'Slow')

# Configure output
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
if ($OutputFormat -ne 'None') {
    $pesterConfig.TestResult.Enabled = $true
    $pesterConfig.TestResult.OutputPath = Join-Path $ResultsPath "TestResults_${TestType}_${timestamp}.xml"
    $pesterConfig.TestResult.OutputFormat = $OutputFormat
    Write-Host "→ Test results will be saved to: $($pesterConfig.TestResult.OutputPath.Value)" -ForegroundColor Yellow
}

# Configure code coverage
if ($CodeCoverage) {
    Write-Host "→ Code coverage analysis enabled (minimum: $MinimumCoverage%)" -ForegroundColor Yellow

    # Find all PowerShell scripts to analyze
    $scriptsToAnalyze = @()
    $scriptsToAnalyze += Get-ChildItem -Path $PSScriptRoot -Recurse -Filter "*.ps1" |
        Where-Object {
            $_.FullName -notlike "*\Tests\*" -and
            $_.FullName -notlike "*\TestResults\*" -and
            $_.Name -ne "Run-Tests.ps1"
        } |
        Select-Object -ExpandProperty FullName

    # Exclude specified paths
    if ($ExcludePath.Count -gt 0) {
        $scriptsToAnalyze = $scriptsToAnalyze | Where-Object {
            $script = $_
            $excluded = $false
            foreach ($exclude in $ExcludePath) {
                if ($script -like "*$exclude*") {
                    $excluded = $true
                    break
                }
            }
            -not $excluded
        }
    }

    if ($scriptsToAnalyze.Count -gt 0) {
        $pesterConfig.CodeCoverage.Enabled = $true
        $pesterConfig.CodeCoverage.Path = $scriptsToAnalyze
        $pesterConfig.CodeCoverage.OutputPath = Join-Path $CoveragePath "Coverage_${TestType}_${timestamp}.xml"
        $pesterConfig.CodeCoverage.OutputFormat = 'CoverageGutters'

        Write-Host "→ Analyzing $($scriptsToAnalyze.Count) script files for coverage" -ForegroundColor Yellow
    } else {
        Write-Warning "No scripts found to analyze for code coverage"
        $CodeCoverage = $false
    }
}

# Configure output verbosity
if ($VerbosePreference -eq 'Continue') {
    $pesterConfig.Output.Verbosity = 'Detailed'
} else {
    $pesterConfig.Output.Verbosity = 'Normal'
}

# Run tests
Write-Host "`nExecuting tests..." -ForegroundColor Cyan
Write-Host ("=" * 60) -ForegroundColor DarkGray

try {
    $testResults = Invoke-Pester -Configuration $pesterConfig

    # Display results summary
    Write-Host "`n" + ("=" * 60) -ForegroundColor DarkGray
    Write-Host "TEST RESULTS SUMMARY" -ForegroundColor Cyan
    Write-Host ("=" * 60) -ForegroundColor DarkGray

    Write-Host "Total Tests:    $($testResults.TotalCount)" -ForegroundColor White
    Write-Host "Passed:         $($testResults.PassedCount)" -ForegroundColor Green
    Write-Host "Failed:         $($testResults.FailedCount)" -ForegroundColor $(if ($testResults.FailedCount -eq 0) { 'Green' } else { 'Red' })
    Write-Host "Skipped:        $($testResults.SkippedCount)" -ForegroundColor Yellow
    Write-Host "Not Run:        $($testResults.NotRunCount)" -ForegroundColor Gray

    if ($testResults.TotalCount -gt 0) {
        $passRate = [math]::Round(($testResults.PassedCount / $testResults.TotalCount) * 100, 2)
        Write-Host "Pass Rate:      $passRate%" -ForegroundColor $(if ($passRate -eq 100) { 'Green' } elseif ($passRate -ge 80) { 'Yellow' } else { 'Red' })
    }

    Write-Host "Duration:       $($testResults.Duration.TotalSeconds) seconds" -ForegroundColor Cyan

    # Display code coverage results
    if ($CodeCoverage -and $testResults.CodeCoverage) {
        Write-Host "`n" + ("=" * 60) -ForegroundColor DarkGray
        Write-Host "CODE COVERAGE SUMMARY" -ForegroundColor Cyan
        Write-Host ("=" * 60) -ForegroundColor DarkGray

        $coverage = $testResults.CodeCoverage
        if ($coverage.CoveragePercent) {
            $coveragePercent = [math]::Round($coverage.CoveragePercent, 2)
            $coverageColor = if ($coveragePercent -ge $MinimumCoverage) { 'Green' }
                            elseif ($coveragePercent -ge ($MinimumCoverage * 0.9)) { 'Yellow' }
                            else { 'Red' }

            Write-Host "Coverage:       $coveragePercent%" -ForegroundColor $coverageColor
            Write-Host "Required:       $MinimumCoverage%" -ForegroundColor White
            Write-Host "Analyzed Files: $($coverage.AnalyzedFiles)" -ForegroundColor White
            Write-Host "Covered Lines:  $($coverage.CoveredLines)" -ForegroundColor Green
            Write-Host "Missed Lines:   $($coverage.MissedLines)" -ForegroundColor Red

            # Check minimum coverage requirement
            if ($coveragePercent -lt $MinimumCoverage) {
                Write-Warning "`nCode coverage ($coveragePercent%) is below the minimum requirement ($MinimumCoverage%)"
                $exitCode = 2
            }
        } else {
            Write-Warning "Code coverage data is not available"
        }

        if ($pesterConfig.CodeCoverage.OutputPath.Value) {
            Write-Host "`nCoverage report saved to: $($pesterConfig.CodeCoverage.OutputPath.Value)" -ForegroundColor Cyan
        }
    }

    # Display failed test details
    if ($testResults.FailedCount -gt 0) {
        Write-Host "`n" + ("=" * 60) -ForegroundColor DarkGray
        Write-Host "FAILED TESTS" -ForegroundColor Red
        Write-Host ("=" * 60) -ForegroundColor DarkGray

        foreach ($test in $testResults.Failed) {
            Write-Host "`n❌ $($test.ExpandedPath)" -ForegroundColor Red
            Write-Host "   Error: $($test.ErrorRecord.Exception.Message)" -ForegroundColor Red
            if ($test.ErrorRecord.ScriptStackTrace) {
                Write-Host "   Stack: $($test.ErrorRecord.ScriptStackTrace.Split("`n")[0])" -ForegroundColor DarkRed
            }
        }

        $exitCode = 1
    } else {
        Write-Host "`n✅ All tests passed successfully!" -ForegroundColor Green
        $exitCode = 0
    }

    # Save results summary
    $summaryPath = Join-Path $ResultsPath "Summary_${TestType}_${timestamp}.json"
    $summary = @{
        TestType = $TestType
        Timestamp = $timestamp
        TotalTests = $testResults.TotalCount
        Passed = $testResults.PassedCount
        Failed = $testResults.FailedCount
        Skipped = $testResults.SkippedCount
        Duration = $testResults.Duration.TotalSeconds
        PassRate = if ($testResults.TotalCount -gt 0) { $passRate } else { 0 }
    }

    if ($CodeCoverage -and $testResults.CodeCoverage) {
        $summary.CodeCoverage = @{
            Percentage = $coveragePercent
            CoveredLines = $coverage.CoveredLines
            MissedLines = $coverage.MissedLines
            AnalyzedFiles = $coverage.AnalyzedFiles
        }
    }

    $summary | ConvertTo-Json -Depth 3 | Set-Content -Path $summaryPath
    Write-Host "`nTest summary saved to: $summaryPath" -ForegroundColor Cyan

    # Return results if PassThru is specified
    if ($PassThru) {
        return $testResults
    }

    # Exit with appropriate code
    exit $exitCode

} catch {
    Write-Error "Test execution failed: $_"
    Write-Error $_.ScriptStackTrace
    exit 99
}