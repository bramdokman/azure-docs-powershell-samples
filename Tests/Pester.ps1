# Pester Configuration File
# This file sets up the Pester test framework configuration

$PesterPreference = [PesterConfiguration]@{
    Should = @{
        ErrorAction = 'Stop'
    }

    Output = @{
        Verbosity = 'Detailed'
    }

    TestResult = @{
        Enabled      = $true
        OutputFormat = 'NUnitXml'
        OutputPath   = './TestResults/TestResult.xml'
    }

    CodeCoverage = @{
        Enabled      = $true
        OutputFormat = 'JaCoCo'
        OutputPath   = './TestResults/Coverage.xml'
        Path         = @(
            './api-management/**/*.ps1'
            './app-service/**/*.ps1'
            './application-gateway/**/*.ps1'
            './virtual-machine/**/*.ps1'
            './virtual-machine-scale-sets/**/*.ps1'
            './storage/**/*.ps1'
            './sql-database/**/*.ps1'
        )
        ExcludeTests = $true
        RecursePaths = $true
    }

    Run = @{
        PassThru = $true
        Path     = @('./Tests')
        Exit     = $false
    }
}

Export-ModuleMember -Variable PesterPreference