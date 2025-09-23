# Pester Configuration for Azure PowerShell Samples
# This file configures the test framework for comprehensive coverage

$PesterPreference = [PesterConfiguration]@{
    Run = @{
        Path = @('./Tests')
        Exit = $false
        PassThru = $true
    }

    CodeCoverage = @{
        Enabled = $true
        Path = @(
            './api-management/*.ps1',
            './virtual-machine/*.ps1',
            './virtual-machine-scale-sets/*.ps1',
            './app-service/*.ps1',
            './storage/*.ps1',
            './sql-database/*.ps1'
        )
        OutputFormat = 'CoverageGutters'
        OutputPath = './TestResults/coverage.xml'
        RecursePaths = $true
        UseBreakpoints = $false
        CoveragePercentTarget = 80
    }

    TestResult = @{
        Enabled = $true
        OutputFormat = 'NUnitXML'
        OutputPath = './TestResults/testResults.xml'
        TestSuiteName = 'Azure PowerShell Samples'
    }

    Output = @{
        Verbosity = 'Detailed'
        StackTraceVerbosity = 'Filtered'
        CIFormat = 'GitHubActions'
    }

    Should = @{
        ErrorAction = 'Stop'
    }

    Debug = @{
        ShowNavigationMarkers = $true
        WriteDebugMessages = $false
        ShowFullErrors = $true
    }
}

# Function to run tests with coverage reporting
function Invoke-TestWithCoverage {
    [CmdletBinding()]
    param(
        [string]$Path = './Tests',
        [string]$OutputPath = './TestResults',
        [int]$MinCoveragePercent = 80
    )

    # Ensure output directory exists
    if (-not (Test-Path $OutputPath)) {
        New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null
    }

    # Run tests with coverage
    $result = Invoke-Pester -Configuration $PesterPreference

    # Generate coverage report
    if ($result.CodeCoverage) {
        $coverage = ($result.CodeCoverage.CoveragePercent)
        Write-Host "Code Coverage: $coverage%" -ForegroundColor $(if ($coverage -ge $MinCoveragePercent) { 'Green' } else { 'Red' })

        # Generate HTML report if coverage is enabled
        if ($coverage) {
            $htmlReport = @"
<!DOCTYPE html>
<html>
<head>
    <title>Azure PowerShell Samples - Test Coverage Report</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 20px; }
        h1 { color: #0066cc; }
        .summary { background: #f0f0f0; padding: 15px; border-radius: 5px; margin: 20px 0; }
        .coverage-good { color: green; font-weight: bold; }
        .coverage-bad { color: red; font-weight: bold; }
        table { border-collapse: collapse; width: 100%; }
        th, td { border: 1px solid #ddd; padding: 8px; text-align: left; }
        th { background-color: #f2f2f2; }
    </style>
</head>
<body>
    <h1>Test Coverage Report</h1>
    <div class="summary">
        <h2>Summary</h2>
        <p>Total Coverage: <span class="$(if ($coverage -ge $MinCoveragePercent) { 'coverage-good' } else { 'coverage-bad' })">$coverage%</span></p>
        <p>Tests Passed: $($result.PassedCount)</p>
        <p>Tests Failed: $($result.FailedCount)</p>
        <p>Tests Skipped: $($result.SkippedCount)</p>
        <p>Total Tests: $($result.TotalCount)</p>
    </div>
    <h2>Coverage Details</h2>
    <table>
        <tr><th>File</th><th>Coverage %</th><th>Lines Covered</th><th>Total Lines</th></tr>
"@

            if ($result.CodeCoverage.AnalyzedFiles) {
                foreach ($file in $result.CodeCoverage.AnalyzedFiles) {
                    $fileCoverage = [math]::Round(($file.CoveredCommands.Count / $file.AnalyzableCommands.Count) * 100, 2)
                    $htmlReport += "<tr><td>$($file.Path)</td><td>$fileCoverage%</td><td>$($file.CoveredCommands.Count)</td><td>$($file.AnalyzableCommands.Count)</td></tr>"
                }
            }

            $htmlReport += @"
    </table>
</body>
</html>
"@

            $htmlReport | Out-File -FilePath "$OutputPath/coverageReport.html" -Encoding UTF8
        }
    }

    return $result
}