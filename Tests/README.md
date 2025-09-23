# Azure PowerShell Samples - Test Suite

## Overview

This comprehensive test suite provides unit tests, integration tests, and edge case testing for Azure PowerShell sample scripts. The suite uses the Pester testing framework and includes automated coverage reporting.

## Test Structure

```
Tests/
├── Unit/                      # Unit tests for individual components
│   ├── ApiManagement.Tests.ps1
│   └── VirtualMachine.Tests.ps1
├── Integration/               # End-to-end integration tests
│   └── EndToEnd.Tests.ps1
├── EdgeCases/                 # Boundary and edge case tests
│   └── BoundaryConditions.Tests.ps1
├── Test-Helper.ps1            # Helper functions and mocks
├── PesterConfiguration.ps1    # Test framework configuration
└── README.md
```

## Features

### ✅ Comprehensive Testing
- **Unit Tests**: Test individual functions and scripts in isolation
- **Integration Tests**: Validate end-to-end workflows and service interactions
- **Edge Case Tests**: Test boundary conditions, error handling, and validation

### 📊 Coverage Reporting
- **HTML Reports**: Interactive coverage reports with detailed metrics
- **XML Reports**: JaCoCo and NUnit format for CI/CD integration
- **JSON Reports**: Machine-readable format for automation
- **Coverage Targets**: Configurable minimum coverage thresholds

### 🔧 Test Infrastructure
- **Mock Framework**: Comprehensive mocks for Azure services
- **Helper Functions**: Reusable test utilities and validators
- **Data Generators**: Test data generation for various scenarios
- **Parallel Execution**: Support for concurrent test execution

## Prerequisites

- PowerShell 7.0 or higher
- Pester 5.0 or higher
- Az PowerShell module (for integration tests)

## Installation

```powershell
# Install required modules
Install-Module -Name Pester -MinimumVersion 5.0 -Force -Scope CurrentUser
Install-Module -Name Az -Force -Scope CurrentUser -AllowClobber
```

## Running Tests

### Quick Start

```powershell
# Run all tests with default settings
./Invoke-Tests.ps1
```

### Specific Test Types

```powershell
# Run only unit tests
./Invoke-Tests.ps1 -TestType Unit

# Run only integration tests
./Invoke-Tests.ps1 -TestType Integration

# Run only edge case tests
./Invoke-Tests.ps1 -TestType EdgeCase
```

### With Coverage Requirements

```powershell
# Run all tests with 80% minimum coverage requirement
./Invoke-Tests.ps1 -TestType All -MinCoverage 80 -FailOnLowCoverage

# Generate HTML coverage report
./Invoke-Tests.ps1 -OutputFormat Html

# Generate all report formats
./Invoke-Tests.ps1 -OutputFormat All
```

### Advanced Options

```powershell
# Verbose output with custom output path
./Invoke-Tests.ps1 -Verbose -OutputPath ./MyTestResults

# Run tests for specific service
Invoke-Pester -Path ./Tests/Unit/ApiManagement.Tests.ps1 -Output Detailed
```

## Test Categories

### Unit Tests
Tests individual PowerShell scripts and functions:
- API Management service creation
- Virtual Machine disk management
- Storage account operations
- Resource group management
- Parameter validation
- Error handling

### Integration Tests
Tests complete workflows and service interactions:
- End-to-end API Management provisioning
- VM creation with managed disks
- Cross-service integration (API Management + Application Gateway)
- Error recovery and rollback scenarios

### Edge Case Tests
Tests boundary conditions and validation:
- Resource naming (min/max length, special characters)
- Disk size boundaries (min: 1GB, max: 32TB)
- Storage account type validation
- Network configuration (IP addresses, CIDR notation)
- Concurrency and rate limiting
- Input sanitization (SQL injection, path traversal)

## Coverage Targets

| Category | Target | Description |
|----------|--------|-------------|
| Unit Tests | 90% | Core functionality coverage |
| Integration Tests | 80% | Workflow coverage |
| Edge Cases | 70% | Boundary condition coverage |
| Overall | 80% | Combined coverage target |

## Mock Framework

The test suite includes comprehensive mocks for Azure services:

```powershell
# Available mock functions
Mock-AzureContext        # Azure subscription context
Mock-ResourceGroup       # Resource group operations
Mock-ApiManagement      # API Management services
Mock-VirtualMachine     # Virtual machine operations
Mock-Storage            # Storage account operations
Mock-Disk              # Managed disk operations
```

## Helper Functions

```powershell
# Test utilities
Test-ScriptSyntax           # Validate PowerShell syntax
Test-RequiredParameters     # Check for required variables
Test-AzureCommandExists     # Verify Azure commands present

# Data generators
Get-TestResourceGroupName   # Generate test resource group name
Get-TestLocation           # Get test Azure location
Get-TestSubscriptionId     # Get test subscription ID
Get-TestAdminEmail        # Get test admin email
```

## CI/CD Integration

### GitHub Actions

The repository includes a GitHub Actions workflow for automated testing:

```yaml
# .github/workflows/test-coverage.yml
- Runs on multiple OS (Ubuntu, Windows, macOS)
- Tests multiple PowerShell versions (7.2, 7.3, 7.4)
- Generates coverage reports
- Publishes test results
- Creates coverage badges
```

### Local CI Simulation

```powershell
# Simulate CI environment locally
$env:CI = $true
./Invoke-Tests.ps1 -TestType All -MinCoverage 80 -FailOnLowCoverage
```

## Best Practices

### Writing New Tests

1. **Use Descriptive Names**: Test names should clearly describe what is being tested
2. **Arrange-Act-Assert**: Follow the AAA pattern for test structure
3. **Mock External Dependencies**: Always mock Azure service calls
4. **Test One Thing**: Each test should validate a single behavior
5. **Clean Up**: Ensure tests don't leave artifacts

### Test Organization

```powershell
Describe "Service Feature" -Tags 'Unit', 'ServiceName' {
    Context "When specific condition" {
        BeforeAll {
            # Setup mocks and test data
        }

        It "Should expected behavior" {
            # Arrange
            $input = "test-data"

            # Act
            $result = Invoke-Function -Parameter $input

            # Assert
            $result | Should -Be "expected-output"
        }

        AfterAll {
            # Cleanup if needed
        }
    }
}
```

## Troubleshooting

### Common Issues

**Issue**: Tests fail with "Module not found"
```powershell
# Solution: Install required modules
Install-Module -Name Pester -Force
Install-Module -Name Az -Force
```

**Issue**: Coverage reports not generating
```powershell
# Solution: Ensure output directory exists and has write permissions
New-Item -ItemType Directory -Path ./TestResults -Force
```

**Issue**: Mock not working as expected
```powershell
# Solution: Ensure mock scope is correct
Mock Get-AzContext -MockWith { return @{} } -ModuleName Az.Accounts
```

## Contributing

When adding new PowerShell scripts:

1. Create corresponding unit tests in `Tests/Unit/`
2. Add integration tests if script interacts with multiple services
3. Include edge case tests for input validation
4. Ensure coverage meets minimum targets
5. Update this README with new test descriptions

## Coverage Reports

After running tests, coverage reports are available in:
- `TestResults/coverageReport.html` - Interactive HTML report
- `TestResults/coverage.xml` - JaCoCo XML format
- `TestResults/testResults.xml` - NUnit test results
- `TestResults/coverageReport.json` - JSON format for automation

## License

This test suite follows the same license as the main repository.