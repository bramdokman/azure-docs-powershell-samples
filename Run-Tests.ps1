#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Runs Pester tests with code coverage for Azure PowerShell samples

.DESCRIPTION
    This script runs all Pester tests and generates code coverage reports.
    It supports different test types (Unit, Integration, EdgeCase) and
    can output reports in multiple formats.

.PARAMETER TestType
    Specifies which tests to run. Options: All, Unit, Integration, EdgeCase
    Default: All

.PARAMETER CodeCoverage
    Enable code coverage analysis
    Default: $true

.PARAMETER OutputFormat
    Coverage report format. Options: JaCoCo, Cobertura, CoverageGutters
    Default: JaCoCo

.PARAMETER MinCoveragePercent
    Minimum acceptable code coverage percentage
    Default: 70

.PARAMETER Detailed
    Show detailed output during test execution
    Default: $false

.EXAMPLE
    .\Run-Tests.ps1
    Runs all tests with default settings

.EXAMPLE
    .\Run-Tests.ps1 -TestType Unit -MinCoveragePercent 80
    Runs only unit tests with 80% minimum coverage requirement

.EXAMPLE
    .\Run-Tests.ps1 -TestType Integration -CodeCoverage $false
    Runs integration tests without code coverage
#>

[CmdletBinding()]
param(
    [ValidateSet('All', 'Unit', 'Integration', 'EdgeCase')]
    [string]$TestType = 'All',

    [bool]$CodeCoverage = $true,

    [ValidateSet('JaCoCo', 'Cobertura', 'CoverageGutters')]
    [string]$OutputFormat = 'JaCoCo',

    [ValidateRange(0, 100)]
    [int]$MinCoveragePercent = 70,

    [switch]$Detailed
)

# Error handling
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# Script configuration
$script:TestRootPath = Join-Path $PSScriptRoot 'Tests'
$script:TestResultsPath = Join-Path $PSScriptRoot 'TestResults'
$script:CoveragePath = Join-Path $script:TestResultsPath 'Coverage'

# Ensure required directories exist
function Initialize-TestEnvironment {
    Write-Host "Initializing test environment..." -ForegroundColor Cyan

    # Create test results directory
    if (!(Test-Path $script:TestResultsPath)) {
        New-Item -ItemType Directory -Path $script:TestResultsPath -Force | Out-Null
        Write-Host "Created TestResults directory" -ForegroundColor Green
    }

    # Create coverage directory
    if (!(Test-Path $script:CoveragePath)) {
        New-Item -ItemType Directory -Path $script:CoveragePath -Force | Out-Null
        Write-Host "Created Coverage directory" -ForegroundColor Green
    }

    # Clean up previous results
    Get-ChildItem -Path $script:TestResultsPath -Filter "*.xml" | Remove-Item -Force
    Write-Host "Cleaned up previous test results" -ForegroundColor Green
}

# Install or update Pester if needed
function Install-PesterIfNeeded {
    Write-Host "Checking Pester installation..." -ForegroundColor Cyan

    $requiredVersion = '5.3.0'
    $pester = Get-Module -ListAvailable -Name Pester | Where-Object { $_.Version -ge $requiredVersion }

    if (!$pester) {
        Write-Host "Installing Pester $requiredVersion..." -ForegroundColor Yellow
        Install-Module -Name Pester -MinimumVersion $requiredVersion -Force -SkipPublisherCheck
        Write-Host "Pester installed successfully" -ForegroundColor Green
    }
    else {
        Write-Host "Pester $($pester.Version) is already installed" -ForegroundColor Green
    }

    Import-Module Pester -MinimumVersion $requiredVersion -Force
}

# Get test files based on test type
function Get-TestFiles {
    param([string]$Type)

    $testFiles = @()

    switch ($Type) {
        'Unit' {
            $testFiles = Get-ChildItem -Path "$script:TestRootPath\Unit" -Filter "*.Tests.ps1" -Recurse
        }
        'Integration' {
            $testFiles = Get-ChildItem -Path "$script:TestRootPath\Integration" -Filter "*.Tests.ps1" -Recurse
        }
        'EdgeCase' {
            $testFiles = Get-ChildItem -Path "$script:TestRootPath\EdgeCases" -Filter "*.Tests.ps1" -Recurse
        }
        'All' {
            $testFiles = Get-ChildItem -Path $script:TestRootPath -Filter "*.Tests.ps1" -Recurse
        }
    }

    return $testFiles
}

# Get PowerShell files for code coverage
function Get-CoverageFiles {
    $coverageFiles = @()

    # Get all PowerShell files from main directories
    $directories = @(
        'api-management',
        'app-service',
        'application-gateway',
        'virtual-machine',
        'virtual-machine-scale-sets',
        'storage',
        'sql-database',
        'cosmosdb',
        'event-grid',
        'service-fabric'
    )

    foreach ($dir in $directories) {
        $path = Join-Path $PSScriptRoot $dir
        if (Test-Path $path) {
            $files = Get-ChildItem -Path $path -Filter "*.ps1" -Recurse |
                     Where-Object { $_.FullName -notmatch '\\Tests\\' }
            $coverageFiles += $files
        }
    }

    return $coverageFiles
}

# Run Pester tests
function Invoke-PesterTests {
    param(
        [string]$Type,
        [bool]$EnableCoverage,
        [string]$CoverageFormat
    )

    Write-Host "`nRunning $Type tests..." -ForegroundColor Cyan

    # Get test files
    $testFiles = Get-TestFiles -Type $Type
    if ($testFiles.Count -eq 0) {
        Write-Warning "No test files found for type: $Type"
        return $null
    }

    Write-Host "Found $($testFiles.Count) test file(s)" -ForegroundColor Green

    # Configure Pester
    $pesterConfig = [PesterConfiguration]@{
        Run = @{
            Path = $testFiles.FullName
            PassThru = $true
        }
        Output = @{
            Verbosity = if ($Detailed) { 'Detailed' } else { 'Normal' }
        }
        TestResult = @{
            Enabled = $true
            OutputFormat = 'NUnitXml'
            OutputPath = Join-Path $script:TestResultsPath "TestResults_$Type.xml"
        }
    }

    # Add code coverage if enabled
    if ($EnableCoverage) {
        $coverageFiles = Get-CoverageFiles

        if ($coverageFiles.Count -gt 0) {
            Write-Host "Analyzing code coverage for $($coverageFiles.Count) file(s)" -ForegroundColor Green

            $pesterConfig.CodeCoverage = @{
                Enabled = $true
                OutputFormat = $CoverageFormat
                OutputPath = Join-Path $script:CoveragePath "Coverage_$Type.$($CoverageFormat.ToLower())"
                Path = $coverageFiles.FullName
                ExcludeTests = $true
                RecursePaths = $false
            }
        }
        else {
            Write-Warning "No files found for code coverage analysis"
        }
    }

    # Run tests
    $results = Invoke-Pester -Configuration $pesterConfig

    return $results
}

# Generate coverage report
function Write-CoverageReport {
    param($Results)

    if (!$Results -or !$Results.CodeCoverage) {
        Write-Warning "No code coverage data available"
        return
    }

    $coverage = $Results.CodeCoverage
    $coveragePercent = 0

    if ($coverage.NumberOfCommandsAnalyzed -gt 0) {
        $coveragePercent = [Math]::Round(
            ($coverage.NumberOfCommandsExecuted / $coverage.NumberOfCommandsAnalyzed) * 100,
            2
        )
    }

    Write-Host "`n" -NoNewline
    Write-Host "=" * 60 -ForegroundColor Cyan
    Write-Host "CODE COVERAGE REPORT" -ForegroundColor Cyan
    Write-Host "=" * 60 -ForegroundColor Cyan

    Write-Host "Total Commands Analyzed: " -NoNewline
    Write-Host $coverage.NumberOfCommandsAnalyzed -ForegroundColor Yellow

    Write-Host "Commands Executed: " -NoNewline
    Write-Host $coverage.NumberOfCommandsExecuted -ForegroundColor Yellow

    Write-Host "Commands Missed: " -NoNewline
    Write-Host $coverage.NumberOfCommandsMissed -ForegroundColor Yellow

    Write-Host "Coverage Percentage: " -NoNewline
    if ($coveragePercent -ge $MinCoveragePercent) {
        Write-Host "$coveragePercent%" -ForegroundColor Green
    }
    else {
        Write-Host "$coveragePercent%" -ForegroundColor Red
    }

    Write-Host "Minimum Required: " -NoNewline
    Write-Host "$MinCoveragePercent%" -ForegroundColor Yellow

    Write-Host "=" * 60 -ForegroundColor Cyan

    # Check if coverage meets minimum requirement
    if ($coveragePercent -lt $MinCoveragePercent) {
        Write-Warning "Code coverage ($coveragePercent%) is below the minimum requirement ($MinCoveragePercent%)"
        return $false
    }
    else {
        Write-Host "✓ Code coverage meets minimum requirement" -ForegroundColor Green
        return $true
    }
}

# Generate HTML report
function New-HtmlReport {
    param($Results, [string]$Type)

    $htmlPath = Join-Path $script:TestResultsPath "TestReport_$Type.html"

    $html = @"
<!DOCTYPE html>
<html>
<head>
    <title>Test Report - $Type</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 20px; }
        h1 { color: #333; }
        .summary { background: #f0f0f0; padding: 15px; border-radius: 5px; margin: 20px 0; }
        .passed { color: green; font-weight: bold; }
        .failed { color: red; font-weight: bold; }
        .skipped { color: orange; font-weight: bold; }
        table { border-collapse: collapse; width: 100%; }
        th, td { border: 1px solid #ddd; padding: 8px; text-align: left; }
        th { background-color: #4CAF50; color: white; }
        tr:nth-child(even) { background-color: #f2f2f2; }
    </style>
</head>
<body>
    <h1>Test Execution Report - $Type Tests</h1>
    <div class="summary">
        <h2>Summary</h2>
        <p>Total Tests: <strong>$($Results.TotalCount)</strong></p>
        <p>Passed: <span class="passed">$($Results.PassedCount)</span></p>
        <p>Failed: <span class="failed">$($Results.FailedCount)</span></p>
        <p>Skipped: <span class="skipped">$($Results.SkippedCount)</span></p>
        <p>Duration: <strong>$($Results.Duration)</strong></p>
"@

    if ($Results.CodeCoverage) {
        $coveragePercent = 0
        if ($Results.CodeCoverage.NumberOfCommandsAnalyzed -gt 0) {
            $coveragePercent = [Math]::Round(
                ($Results.CodeCoverage.NumberOfCommandsExecuted / $Results.CodeCoverage.NumberOfCommandsAnalyzed) * 100,
                2
            )
        }

        $html += @"
        <h3>Code Coverage</h3>
        <p>Coverage: <strong>$coveragePercent%</strong></p>
        <p>Commands Analyzed: $($Results.CodeCoverage.NumberOfCommandsAnalyzed)</p>
        <p>Commands Executed: $($Results.CodeCoverage.NumberOfCommandsExecuted)</p>
"@
    }

    $html += @"
    </div>
    <h2>Test Results</h2>
    <table>
        <tr>
            <th>Test Name</th>
            <th>Result</th>
            <th>Duration (ms)</th>
        </tr>
"@

    foreach ($test in $Results.Tests) {
        $resultClass = switch ($test.Result) {
            'Passed' { 'passed' }
            'Failed' { 'failed' }
            'Skipped' { 'skipped' }
            default { '' }
        }

        $duration = [Math]::Round($test.Duration.TotalMilliseconds, 2)

        $html += @"
        <tr>
            <td>$($test.Name)</td>
            <td class="$resultClass">$($test.Result)</td>
            <td>$duration</td>
        </tr>
"@
    }

    $html += @"
    </table>
</body>
</html>
"@

    $html | Out-File -FilePath $htmlPath -Encoding UTF8
    Write-Host "HTML report saved to: $htmlPath" -ForegroundColor Green
}

# Main execution
function Main {
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "  Azure PowerShell Samples Test Runner  " -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan

    # Initialize environment
    Initialize-TestEnvironment
    Install-PesterIfNeeded

    # Run tests
    $results = Invoke-PesterTests -Type $TestType `
                                 -EnableCoverage $CodeCoverage `
                                 -CoverageFormat $OutputFormat

    if ($results) {
        # Display test results summary
        Write-Host "`n" -NoNewline
        Write-Host "=" * 60 -ForegroundColor Cyan
        Write-Host "TEST EXECUTION SUMMARY" -ForegroundColor Cyan
        Write-Host "=" * 60 -ForegroundColor Cyan

        Write-Host "Total Tests: " -NoNewline
        Write-Host $results.TotalCount -ForegroundColor Yellow

        Write-Host "Passed: " -NoNewline
        Write-Host $results.PassedCount -ForegroundColor Green

        Write-Host "Failed: " -NoNewline
        if ($results.FailedCount -gt 0) {
            Write-Host $results.FailedCount -ForegroundColor Red
        }
        else {
            Write-Host $results.FailedCount -ForegroundColor Green
        }

        Write-Host "Skipped: " -NoNewline
        Write-Host $results.SkippedCount -ForegroundColor Yellow

        Write-Host "Duration: " -NoNewline
        Write-Host $results.Duration -ForegroundColor Yellow

        Write-Host "=" * 60 -ForegroundColor Cyan

        # Generate coverage report
        $coveragePassed = $true
        if ($CodeCoverage) {
            $coveragePassed = Write-CoverageReport -Results $results
        }

        # Generate HTML report
        New-HtmlReport -Results $results -Type $TestType

        # Exit with appropriate code
        if ($results.FailedCount -gt 0 -or !$coveragePassed) {
            Write-Host "`n✗ Tests or coverage requirements not met" -ForegroundColor Red
            exit 1
        }
        else {
            Write-Host "`n✓ All tests passed successfully!" -ForegroundColor Green
            exit 0
        }
    }
    else {
        Write-Warning "No test results available"
        exit 1
    }
}

# Run main function
Main