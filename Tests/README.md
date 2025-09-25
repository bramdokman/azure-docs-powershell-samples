# Test Infrastructure for Azure PowerShell Samples

This directory contains comprehensive test coverage for Azure PowerShell sample scripts using the Pester testing framework.

## Overview

Our testing infrastructure provides:
- **Unit Tests**: Isolated testing of individual PowerShell functions and cmdlets
- **Integration Tests**: End-to-end testing of Azure resource workflows
- **Edge Case Tests**: Boundary condition and error handling validation
- **Code Coverage**: Automated coverage reporting with configurable thresholds

## Directory Structure

```
Tests/
├── README.md                 # This file
├── Pester.ps1               # Pester configuration
├── Unit/                    # Unit test files
│   ├── ApiManagement.Tests.ps1
│   └── VirtualMachineScaleSets.Tests.ps1
├── Integration/             # Integration test files
│   └── AzureResources.Tests.ps1
└── EdgeCases/              # Edge case test files
    └── EdgeCase.Tests.ps1
```

## Running Tests

### Prerequisites

1. **PowerShell 7.2+** (or Windows PowerShell 5.1)
2. **Pester 5.3.0+** (automatically installed by test runner)
3. **Azure PowerShell modules** (optional for integration tests)

### Quick Start

Run all tests with default settings:
```powershell
./Run-Tests.ps1
```

### Test Types

Run specific test types:
```powershell
# Unit tests only
./Run-Tests.ps1 -TestType Unit

# Integration tests only
./Run-Tests.ps1 -TestType Integration

# Edge case tests only
./Run-Tests.ps1 -TestType EdgeCase

# All tests (default)
./Run-Tests.ps1 -TestType All
```

### Code Coverage

Control code coverage settings:
```powershell
# With coverage (default)
./Run-Tests.ps1 -CodeCoverage $true

# Without coverage
./Run-Tests.ps1 -CodeCoverage $false

# Set minimum coverage threshold
./Run-Tests.ps1 -MinCoveragePercent 80

# Change coverage format
./Run-Tests.ps1 -OutputFormat JaCoCo  # Default
./Run-Tests.ps1 -OutputFormat Cobertura
./Run-Tests.ps1 -OutputFormat CoverageGutters
```

### Detailed Output

Get verbose test execution details:
```powershell
./Run-Tests.ps1 -Detailed
```

## Test Categories

### Unit Tests

Unit tests validate individual PowerShell scripts in isolation using mocked Azure cmdlets:

- **ApiManagement.Tests.ps1**: Tests for API Management service creation and configuration
- **VirtualMachineScaleSets.Tests.ps1**: Tests for VM Scale Set operations

Features:
- Mocked Azure cmdlets prevent actual resource creation
- Parameter validation
- Error handling scenarios
- Business logic verification

### Integration Tests

Integration tests validate end-to-end workflows:

- **AzureResources.Tests.ps1**: Cross-service integration scenarios

Features:
- Optional real Azure connectivity (`UseRealAzure` flag)
- Resource dependency validation
- Multi-service workflows
- Cleanup automation

### Edge Case Tests

Edge case tests validate boundary conditions and error scenarios:

- **EdgeCase.Tests.ps1**: Comprehensive edge case coverage

Scenarios covered:
- Maximum/minimum parameter values
- Invalid characters and formats
- Resource naming conflicts
- Concurrent operations
- Network failures and retries
- Partial failure recovery

## Coverage Reports

Test results and coverage reports are generated in the `TestResults/` directory:

```
TestResults/
├── TestResults_[Type].xml      # NUnit format test results
├── TestReport_[Type].html      # HTML test report
└── Coverage/
    └── Coverage_[Type].xml      # Coverage data (JaCoCo/Cobertura format)
```

### Coverage Thresholds

Default minimum coverage requirements:
- Unit Tests: 70%
- Integration Tests: 60%
- Edge Case Tests: 65%
- Overall: 70%

## CI/CD Integration

### GitHub Actions

The repository includes GitHub Actions workflow (`.github/workflows/test-coverage.yml`) that:

1. Runs tests on multiple platforms (Ubuntu, Windows, macOS)
2. Tests against multiple PowerShell versions (5.1, 7.2, 7.3, 7.4)
3. Generates and uploads coverage reports
4. Posts coverage summaries to pull requests
5. Runs daily scheduled tests

### Manual Workflow Dispatch

Trigger tests manually from GitHub Actions:
1. Go to Actions tab
2. Select "Test Coverage" workflow
3. Click "Run workflow"
4. Choose test type (All/Unit/Integration/EdgeCase)

## Writing New Tests

### Test File Naming

Follow the naming convention: `[Module].Tests.ps1`

Example: `Storage.Tests.ps1` for storage-related tests

### Test Structure

```powershell
BeforeAll {
    # Setup code, mock definitions
}

Describe 'Feature Name' -Tag 'Unit' {
    Context 'Scenario' {
        It 'Should do something' {
            # Arrange
            $input = "test"

            # Act
            $result = Test-Function -Parameter $input

            # Assert
            $result | Should -Be "expected"
        }
    }
}
```

### Mocking Azure Cmdlets

```powershell
Mock New-AzResourceGroup {
    return @{
        ResourceGroupName = $ResourceGroupName
        Location = $Location
        ProvisioningState = 'Succeeded'
    }
}
```

## Best Practices

1. **Isolation**: Unit tests should not require Azure connectivity
2. **Cleanup**: Integration tests must clean up resources after execution
3. **Idempotency**: Tests should produce consistent results on repeated runs
4. **Performance**: Keep test execution time reasonable (<5 minutes for unit tests)
5. **Documentation**: Add comments explaining complex test scenarios
6. **Coverage**: Aim for >70% code coverage for critical paths

## Troubleshooting

### Common Issues

1. **Pester not found**
   ```powershell
   Install-Module -Name Pester -MinimumVersion 5.3.0 -Force
   ```

2. **Azure module not loaded**
   ```powershell
   Install-Module -Name Az -Force
   Connect-AzAccount  # For integration tests
   ```

3. **Permission errors**
   ```powershell
   # Run PowerShell as Administrator or use -Scope CurrentUser
   Install-Module -Name Pester -Scope CurrentUser
   ```

4. **Test failures on CI**
   - Check if tests require Azure connectivity
   - Verify mock implementations match actual cmdlet signatures
   - Review test logs in GitHub Actions artifacts

## Contributing

When contributing new tests:

1. Follow existing patterns and conventions
2. Include both positive and negative test cases
3. Add edge case coverage for new features
4. Ensure tests pass locally before submitting PR
5. Update this README if adding new test categories

## License

Tests are part of the Azure PowerShell samples repository and follow the same licensing terms.