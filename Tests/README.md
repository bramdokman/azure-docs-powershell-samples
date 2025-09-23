# Azure PowerShell Samples - Test Documentation

## Overview

This test suite provides comprehensive testing coverage for the Azure PowerShell samples repository, including unit tests, integration tests, edge case testing, and code coverage reporting using the Pester framework.

## Test Structure

```
Tests/
├── Unit/                          # Unit tests for individual components
│   ├── VirtualMachineScaleSet.Tests.ps1
│   ├── ApiManagement.Tests.ps1
│   └── EdgeCases.Tests.ps1       # Edge case and boundary testing
├── Integration/                   # End-to-end integration tests
│   └── EndToEnd.Tests.ps1
├── TestResults/                   # Test results and reports (auto-generated)
│   └── Coverage/                  # Code coverage reports
├── TestFramework.ps1              # Test utilities and mock helpers
└── README.md                      # This file
```

## Getting Started

### Prerequisites

- PowerShell 7.0 or higher
- Pester 5.3.0 or higher
- Azure PowerShell modules (for integration tests)

### Installation

```powershell
# Install Pester
Install-Module -Name Pester -MinimumVersion 5.3.0 -Force -Scope CurrentUser

# Install Azure PowerShell modules (optional, for integration tests)
Install-Module -Name Az -Force -Scope CurrentUser
```

## Running Tests

### Quick Start

```powershell
# Run all tests with coverage
./Run-Tests.ps1

# Run specific test types
./Run-Tests.ps1 -TestType Unit
./Run-Tests.ps1 -TestType Integration
./Run-Tests.ps1 -TestType EdgeCase
```

### Advanced Options

```powershell
# Run with custom coverage threshold
./Run-Tests.ps1 -MinimumCoverage 85

# Run with JUnit output format (for CI/CD)
./Run-Tests.ps1 -OutputFormat JUnitXml

# Run without code coverage
./Run-Tests.ps1 -CodeCoverage:$false

# Exclude paths from coverage
./Run-Tests.ps1 -ExcludePath @("*deprecated*", "*experimental*")

# Verbose output
./Run-Tests.ps1 -Verbose
```

## Test Categories

### Unit Tests

Unit tests focus on testing individual PowerShell scripts and functions in isolation using mocked Azure cmdlets.

**Coverage includes:**
- Virtual Machine Scale Sets operations
- API Management configurations
- Storage account management
- Web App deployments
- Network configurations

**Example:**
```powershell
Describe "Simple Scale Set Tests" {
    It "Should create scale set with valid credentials" {
        Mock New-AzVmss { return New-MockVmScaleSet }

        $result = & ".\simple-scale-set.ps1"

        $result | Should -Not -BeNull
    }
}
```

### Integration Tests

Integration tests verify complete workflows and multi-service scenarios.

**Coverage includes:**
- End-to-end VMSS lifecycle management
- API Management service configuration
- Web App deployment pipelines
- Multi-service orchestration

**Example:**
```powershell
Describe "Complete VMSS lifecycle management" {
    It "Should create, scale, and delete VMSS" {
        # Test complete workflow
    }
}
```

### Edge Case Tests

Edge case tests verify behavior at boundaries and with invalid inputs.

**Coverage includes:**
- Resource naming constraints
- Parameter value boundaries
- Special characters handling
- Quota and throttling scenarios
- Concurrent operations
- Network configuration edge cases

**Example:**
```powershell
It "Should validate storage account name constraints" {
    { New-AzStorageAccount -Name "ab" } | Should -Throw "invalid"
}
```

## Test Framework Features

### Mock Helpers

The `TestFramework.ps1` provides mock helpers for common Azure resources:

```powershell
# Create mock resources
$mockRG = New-MockResourceGroup -ResourceGroupName "TestRG"
$mockVM = New-MockVirtualMachine -Name "TestVM"
$mockVMSS = New-MockVmScaleSet -Name "TestScaleSet" -Capacity 3
$mockStorage = New-MockStorageAccount -Name "teststorage"
$mockWebApp = New-MockWebApp -Name "TestWebApp"
```

### Script Testing Utilities

```powershell
# Validate script parameters
Test-ScriptParameters -ScriptPath ".\script.ps1" -Parameters @{
    ResourceGroup = "TestRG"
    Location = "EastUS"
}

# Capture script output
$output = Invoke-ScriptWithCapture -ScriptPath ".\script.ps1" -Parameters @{
    Name = "Test"
}
```

## Code Coverage

### Coverage Metrics

The test suite aims for the following coverage targets:
- **Overall Coverage**: ≥ 80%
- **Critical Paths**: ≥ 90%
- **Error Handling**: ≥ 85%
- **Edge Cases**: ≥ 75%

### Coverage Reports

Coverage reports are generated in multiple formats:
- **Console Output**: Summary displayed after test run
- **XML Report**: `TestResults/Coverage/Coverage_*.xml`
- **JSON Summary**: `TestResults/Summary_*.json`

### Viewing Coverage

```powershell
# Generate coverage report
./Run-Tests.ps1 -CodeCoverage

# View coverage summary
Get-Content .\Tests\TestResults\Summary_*.json | ConvertFrom-Json | Format-List
```

## CI/CD Integration

### GitHub Actions

The repository includes a GitHub Actions workflow (`.github/workflows/tests.yml`) that:
- Runs tests on multiple OS platforms (Ubuntu, Windows, macOS)
- Tests against multiple PowerShell versions (7.2, 7.3, 7.4)
- Generates coverage reports
- Performs code quality analysis
- Runs security scanning

### Running in CI/CD

```yaml
# Example GitHub Actions step
- name: Run Tests
  shell: pwsh
  run: |
    ./Run-Tests.ps1 -TestType All -CodeCoverage -OutputFormat JUnitXml
```

### Azure DevOps

```yaml
# Example Azure DevOps pipeline
- task: PowerShell@2
  inputs:
    filePath: 'Run-Tests.ps1'
    arguments: '-TestType All -CodeCoverage -OutputFormat NUnitXml'
```

## Best Practices

### Writing Tests

1. **Use Descriptive Names**: Test names should clearly describe what is being tested
2. **Mock External Dependencies**: Use mocks for Azure resources to ensure tests are fast and reliable
3. **Test One Thing**: Each test should verify a single behavior
4. **Include Edge Cases**: Test boundaries, invalid inputs, and error conditions
5. **Clean Up Resources**: Ensure tests clean up any resources they create

### Test Organization

1. **Group Related Tests**: Use `Describe` blocks to group related tests
2. **Use Context Blocks**: Use `Context` to provide additional test organization
3. **Tag Tests Appropriately**: Use tags for categorization (e.g., `#Slow`, `#Manual`)
4. **Document Complex Tests**: Add comments explaining complex test logic

### Performance

1. **Use BeforeAll/AfterAll**: Setup and teardown shared resources efficiently
2. **Minimize Mock Complexity**: Keep mocks simple and focused
3. **Parallel Execution**: Tests are designed to run in parallel when possible
4. **Skip Expensive Tests**: Use `-ExcludeTag Slow` to skip time-consuming tests

## Troubleshooting

### Common Issues

**Issue**: Tests fail with "Module not found"
```powershell
# Solution: Install required modules
Install-Module -Name Pester -Force
Install-Module -Name Az -Force
```

**Issue**: Coverage reports not generated
```powershell
# Solution: Ensure scripts exist and are not excluded
./Run-Tests.ps1 -CodeCoverage -Verbose
```

**Issue**: Integration tests fail
```powershell
# Solution: Check Azure credentials and connectivity
Connect-AzAccount
./Run-Tests.ps1 -TestType Integration
```

### Debug Mode

```powershell
# Run tests with debugging
$DebugPreference = 'Continue'
./Run-Tests.ps1 -Verbose

# Run specific test file
Invoke-Pester -Path ".\Tests\Unit\VirtualMachineScaleSet.Tests.ps1" -Output Detailed
```

## Contributing

When adding new PowerShell scripts to the repository:

1. **Add Unit Tests**: Create corresponding unit tests in `Tests/Unit/`
2. **Add Integration Tests**: Update integration tests if applicable
3. **Test Edge Cases**: Add edge case tests for new functionality
4. **Update Documentation**: Update this README if adding new test categories
5. **Maintain Coverage**: Ensure new code maintains ≥80% coverage

## Support

For issues or questions about the test suite:
1. Check the troubleshooting section above
2. Review existing test examples
3. Consult the Pester documentation: https://pester.dev
4. Open an issue in the repository

## License

These tests are provided under the same license as the Azure PowerShell samples repository.