#!/usr/bin/env pwsh
#Requires -Version 7.0
#Requires -Modules Pester

<#
.SYNOPSIS
    Runs the test suite for Azure PowerShell Samples with coverage reporting

.DESCRIPTION
    This script executes all tests (unit, integration, and edge cases) and generates
    comprehensive coverage reports in multiple formats.

.PARAMETER TestType
    Type of tests to run: All, Unit, Integration, EdgeCase

.PARAMETER OutputFormat
    Format for coverage report: Html, Xml, Json, All

.PARAMETER MinCoverage
    Minimum code coverage percentage required (default: 80)

.PARAMETER FailOnLowCoverage
    Exit with error if coverage is below minimum

.EXAMPLE
    ./Invoke-Tests.ps1 -TestType All -OutputFormat Html -MinCoverage 80
#>

[CmdletBinding()]
param(
    [ValidateSet('All', 'Unit', 'Integration', 'EdgeCase')]
    [string]$TestType = 'All',

    [ValidateSet('Html', 'Xml', 'Json', 'All')]
    [string]$OutputFormat = 'Html',

    [ValidateRange(0, 100)]
    [int]$MinCoverage = 80,

    [switch]$FailOnLowCoverage,

    [string]$OutputPath = "./TestResults",

    [switch]$Verbose
)

# Import required modules
Import-Module Pester -Force -MinimumVersion 5.0
Import-Module "$PSScriptRoot/Tests/Test-Helper.ps1" -Force

# Create output directory if it doesn't exist
if (-not (Test-Path $OutputPath)) {
    New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null
    Write-Host "Created test results directory: $OutputPath" -ForegroundColor Green
}

# Configure Pester based on test type
$testPaths = @()
switch ($TestType) {
    'Unit' {
        $testPaths += "$PSScriptRoot/Tests/Unit/*.Tests.ps1"
    }
    'Integration' {
        $testPaths += "$PSScriptRoot/Tests/Integration/*.Tests.ps1"
    }
    'EdgeCase' {
        $testPaths += "$PSScriptRoot/Tests/EdgeCases/*.Tests.ps1"
    }
    'All' {
        $testPaths += "$PSScriptRoot/Tests/Unit/*.Tests.ps1"
        $testPaths += "$PSScriptRoot/Tests/Integration/*.Tests.ps1"
        $testPaths += "$PSScriptRoot/Tests/EdgeCases/*.Tests.ps1"
    }
}

Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Azure PowerShell Samples Test Suite" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "Test Type: $TestType" -ForegroundColor Yellow
Write-Host "Output Format: $OutputFormat" -ForegroundColor Yellow
Write-Host "Minimum Coverage: $MinCoverage%" -ForegroundColor Yellow
Write-Host "Output Path: $OutputPath" -ForegroundColor Yellow
Write-Host "========================================`n" -ForegroundColor Cyan

# Get all PowerShell scripts to analyze for coverage
$scriptsToAnalyze = @()
$scriptsToAnalyze += Get-ChildItem -Path "$PSScriptRoot/api-management" -Filter "*.ps1" -Recurse -File
$scriptsToAnalyze += Get-ChildItem -Path "$PSScriptRoot/virtual-machine" -Filter "*.ps1" -Recurse -File
$scriptsToAnalyze += Get-ChildItem -Path "$PSScriptRoot/virtual-machine-scale-sets" -Filter "*.ps1" -Recurse -File
$scriptsToAnalyze += Get-ChildItem -Path "$PSScriptRoot/app-service" -Filter "*.ps1" -Recurse -File -ErrorAction SilentlyContinue
$scriptsToAnalyze += Get-ChildItem -Path "$PSScriptRoot/storage" -Filter "*.ps1" -Recurse -File -ErrorAction SilentlyContinue

# Filter out test files
$scriptsToAnalyze = $scriptsToAnalyze | Where-Object { $_.FullName -notlike "*/Tests/*" }

Write-Host "Found $($scriptsToAnalyze.Count) scripts to analyze for coverage" -ForegroundColor Green

# Configure Pester
$pesterConfig = [PesterConfiguration]@{
    Run = @{
        Path = $testPaths
        PassThru = $true
    }

    CodeCoverage = @{
        Enabled = $true
        Path = $scriptsToAnalyze.FullName
        OutputFormat = 'JaCoCo'
        OutputPath = "$OutputPath/coverage.xml"
        CoveragePercentTarget = $MinCoverage
    }

    TestResult = @{
        Enabled = $true
        OutputFormat = 'NUnitXml'
        OutputPath = "$OutputPath/testResults.xml"
    }

    Output = @{
        Verbosity = if ($Verbose) { 'Detailed' } else { 'Normal' }
        StackTraceVerbosity = 'Filtered'
    }

    Should = @{
        ErrorAction = 'Continue'
    }
}

# Run tests
Write-Host "Running tests..." -ForegroundColor Yellow
$startTime = Get-Date
$testResult = Invoke-Pester -Configuration $pesterConfig
$endTime = Get-Date
$duration = $endTime - $startTime

# Display results
Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "           Test Results Summary" -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan

Write-Host "Duration: $($duration.ToString('mm\:ss'))" -ForegroundColor White
Write-Host "Total Tests: $($testResult.TotalCount)" -ForegroundColor White

if ($testResult.PassedCount -gt 0) {
    Write-Host "Passed: $($testResult.PassedCount)" -ForegroundColor Green
}
if ($testResult.FailedCount -gt 0) {
    Write-Host "Failed: $($testResult.FailedCount)" -ForegroundColor Red
}
if ($testResult.SkippedCount -gt 0) {
    Write-Host "Skipped: $($testResult.SkippedCount)" -ForegroundColor Yellow
}

# Code Coverage Summary
if ($testResult.CodeCoverage) {
    $coverage = [math]::Round($testResult.CodeCoverage.CoveragePercent, 2)
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "         Code Coverage Summary" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan

    $coverageColor = if ($coverage -ge $MinCoverage) { 'Green' } else { 'Red' }
    Write-Host "Overall Coverage: $coverage%" -ForegroundColor $coverageColor
    Write-Host "Target Coverage: $MinCoverage%" -ForegroundColor White
    Write-Host "Analyzed Files: $($testResult.CodeCoverage.AnalyzedFiles.Count)" -ForegroundColor White

    if ($testResult.CodeCoverage.MissedCommands.Count -gt 0) {
        Write-Host "Uncovered Lines: $($testResult.CodeCoverage.MissedCommands.Count)" -ForegroundColor Yellow
    }
}

# Generate HTML Report
if ($OutputFormat -eq 'Html' -or $OutputFormat -eq 'All') {
    Write-Host "`nGenerating HTML coverage report..." -ForegroundColor Yellow

    $htmlReport = @"
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Azure PowerShell Samples - Test Coverage Report</title>
    <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body {
            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Oxygen, Ubuntu, sans-serif;
            line-height: 1.6;
            color: #333;
            background: #f5f5f5;
        }
        .container { max-width: 1200px; margin: 0 auto; padding: 20px; }
        header {
            background: linear-gradient(135deg, #0066cc 0%, #004499 100%);
            color: white;
            padding: 30px 0;
            margin-bottom: 30px;
            border-radius: 10px;
        }
        h1 { font-size: 2.5em; margin-bottom: 10px; text-align: center; }
        .subtitle { text-align: center; opacity: 0.9; }
        .summary {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(250px, 1fr));
            gap: 20px;
            margin-bottom: 30px;
        }
        .card {
            background: white;
            border-radius: 8px;
            padding: 20px;
            box-shadow: 0 2px 4px rgba(0,0,0,0.1);
        }
        .card h3 {
            color: #0066cc;
            margin-bottom: 15px;
            font-size: 1.2em;
        }
        .metric {
            display: flex;
            justify-content: space-between;
            margin: 10px 0;
            padding: 5px 0;
            border-bottom: 1px solid #eee;
        }
        .metric:last-child { border-bottom: none; }
        .metric-label { color: #666; }
        .metric-value {
            font-weight: bold;
            font-size: 1.1em;
        }
        .coverage-good { color: #28a745; }
        .coverage-warning { color: #ffc107; }
        .coverage-bad { color: #dc3545; }
        .progress-bar {
            width: 100%;
            height: 30px;
            background: #e9ecef;
            border-radius: 15px;
            overflow: hidden;
            margin: 10px 0;
        }
        .progress-fill {
            height: 100%;
            display: flex;
            align-items: center;
            justify-content: center;
            color: white;
            font-weight: bold;
            transition: width 0.3s ease;
        }
        .progress-good { background: linear-gradient(135deg, #28a745, #20c997); }
        .progress-warning { background: linear-gradient(135deg, #ffc107, #fd7e14); }
        .progress-bad { background: linear-gradient(135deg, #dc3545, #c82333); }
        table {
            width: 100%;
            background: white;
            border-radius: 8px;
            overflow: hidden;
            box-shadow: 0 2px 4px rgba(0,0,0,0.1);
        }
        th {
            background: #0066cc;
            color: white;
            padding: 12px;
            text-align: left;
        }
        td {
            padding: 10px 12px;
            border-bottom: 1px solid #eee;
        }
        tr:hover { background: #f8f9fa; }
        tr:last-child td { border-bottom: none; }
        .file-name { font-family: 'Courier New', monospace; font-size: 0.9em; }
        .timestamp {
            text-align: center;
            color: #666;
            margin-top: 30px;
            padding-top: 20px;
            border-top: 1px solid #ddd;
        }
    </style>
</head>
<body>
    <div class="container">
        <header>
            <h1>Azure PowerShell Samples</h1>
            <p class="subtitle">Test Coverage Report</p>
        </header>

        <div class="summary">
            <div class="card">
                <h3>📊 Test Results</h3>
                <div class="metric">
                    <span class="metric-label">Total Tests:</span>
                    <span class="metric-value">$($testResult.TotalCount)</span>
                </div>
                <div class="metric">
                    <span class="metric-label">Passed:</span>
                    <span class="metric-value coverage-good">$($testResult.PassedCount)</span>
                </div>
                <div class="metric">
                    <span class="metric-label">Failed:</span>
                    <span class="metric-value coverage-bad">$($testResult.FailedCount)</span>
                </div>
                <div class="metric">
                    <span class="metric-label">Skipped:</span>
                    <span class="metric-value coverage-warning">$($testResult.SkippedCount)</span>
                </div>
                <div class="metric">
                    <span class="metric-label">Duration:</span>
                    <span class="metric-value">$($duration.ToString('mm\:ss'))</span>
                </div>
            </div>

            <div class="card">
                <h3>🎯 Code Coverage</h3>
                <div class="metric">
                    <span class="metric-label">Overall Coverage:</span>
                    <span class="metric-value $(if ($coverage -ge $MinCoverage) { 'coverage-good' } elseif ($coverage -ge 60) { 'coverage-warning' } else { 'coverage-bad' })">$coverage%</span>
                </div>
                <div class="progress-bar">
                    <div class="progress-fill $(if ($coverage -ge $MinCoverage) { 'progress-good' } elseif ($coverage -ge 60) { 'progress-warning' } else { 'progress-bad' })" style="width: $coverage%;">
                        $coverage%
                    </div>
                </div>
                <div class="metric">
                    <span class="metric-label">Target Coverage:</span>
                    <span class="metric-value">$MinCoverage%</span>
                </div>
                <div class="metric">
                    <span class="metric-label">Files Analyzed:</span>
                    <span class="metric-value">$($scriptsToAnalyze.Count)</span>
                </div>
            </div>

            <div class="card">
                <h3>🔍 Test Categories</h3>
                <div class="metric">
                    <span class="metric-label">Unit Tests:</span>
                    <span class="metric-value">$(($testResult.Tests | Where-Object { 'Unit' -in $_.Tag }).Count)</span>
                </div>
                <div class="metric">
                    <span class="metric-label">Integration Tests:</span>
                    <span class="metric-value">$(($testResult.Tests | Where-Object { 'Integration' -in $_.Tag }).Count)</span>
                </div>
                <div class="metric">
                    <span class="metric-label">Edge Cases:</span>
                    <span class="metric-value">$(($testResult.Tests | Where-Object { 'EdgeCase' -in $_.Tag }).Count)</span>
                </div>
            </div>
        </div>

        <div class="card">
            <h3>📁 File Coverage Details</h3>
            <table>
                <thead>
                    <tr>
                        <th>File</th>
                        <th>Coverage %</th>
                        <th>Lines Covered</th>
                        <th>Total Lines</th>
                    </tr>
                </thead>
                <tbody>
"@

    # Add file coverage details if available
    if ($testResult.CodeCoverage.AnalyzedFiles) {
        foreach ($file in $testResult.CodeCoverage.AnalyzedFiles) {
            $fileName = Split-Path $file.Path -Leaf
            $fileCoverage = if ($file.AnalyzedCommands.Count -gt 0) {
                [math]::Round((($file.AnalyzedCommands.Count - $file.MissedCommands.Count) / $file.AnalyzedCommands.Count) * 100, 2)
            } else { 0 }

            $coverageClass = if ($fileCoverage -ge 80) { 'coverage-good' } elseif ($fileCoverage -ge 60) { 'coverage-warning' } else { 'coverage-bad' }

            $htmlReport += @"
                    <tr>
                        <td class="file-name">$fileName</td>
                        <td class="$coverageClass">$fileCoverage%</td>
                        <td>$($file.AnalyzedCommands.Count - $file.MissedCommands.Count)</td>
                        <td>$($file.AnalyzedCommands.Count)</td>
                    </tr>
"@
        }
    }

    $htmlReport += @"
                </tbody>
            </table>
        </div>

        <p class="timestamp">Report generated on $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')</p>
    </div>
</body>
</html>
"@

    $htmlReport | Out-File -FilePath "$OutputPath/coverageReport.html" -Encoding UTF8
    Write-Host "HTML report generated: $OutputPath/coverageReport.html" -ForegroundColor Green
}

# Generate JSON report if requested
if ($OutputFormat -eq 'Json' -or $OutputFormat -eq 'All') {
    $jsonReport = @{
        Timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        Duration = $duration.TotalSeconds
        TestResults = @{
            Total = $testResult.TotalCount
            Passed = $testResult.PassedCount
            Failed = $testResult.FailedCount
            Skipped = $testResult.SkippedCount
        }
        Coverage = @{
            Percentage = $coverage
            Target = $MinCoverage
            FilesAnalyzed = $scriptsToAnalyze.Count
        }
    } | ConvertTo-Json -Depth 5

    $jsonReport | Out-File -FilePath "$OutputPath/coverageReport.json" -Encoding UTF8
    Write-Host "JSON report generated: $OutputPath/coverageReport.json" -ForegroundColor Green
}

# Check if we should fail on low coverage
if ($FailOnLowCoverage -and $coverage -lt $MinCoverage) {
    Write-Host "`nERROR: Code coverage ($coverage%) is below minimum threshold ($MinCoverage%)" -ForegroundColor Red
    exit 1
}

# Final summary
Write-Host "`n========================================" -ForegroundColor Green
Write-Host "         Test Execution Complete!" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Green

if ($testResult.FailedCount -eq 0) {
    Write-Host "✅ All tests passed successfully!" -ForegroundColor Green
} else {
    Write-Host "⚠️  Some tests failed. Please review the results." -ForegroundColor Yellow
}

if ($coverage -ge $MinCoverage) {
    Write-Host "✅ Code coverage target met: $coverage% >= $MinCoverage%" -ForegroundColor Green
} else {
    Write-Host "⚠️  Code coverage below target: $coverage% < $MinCoverage%" -ForegroundColor Yellow
}

Write-Host "`nReports available in: $OutputPath" -ForegroundColor Cyan