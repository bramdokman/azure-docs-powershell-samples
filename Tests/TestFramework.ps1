# Test Framework Configuration and Helper Functions
# This module provides common test utilities and mocking helpers

$ErrorActionPreference = 'Stop'

# Import required modules
if (-not (Get-Module -ListAvailable -Name Pester)) {
    Write-Warning "Pester module not found. Installing Pester..."
    Install-Module -Name Pester -Force -Scope CurrentUser -MinimumVersion 5.3.0
}

Import-Module Pester -MinimumVersion 5.3.0

# Test configuration
$script:TestConfig = @{
    CoverageEnabled = $true
    CoverageOutputPath = Join-Path $PSScriptRoot "..\TestResults\Coverage"
    TestResultsPath = Join-Path $PSScriptRoot "..\TestResults"
    MinimumCoverage = 80
}

# Ensure test directories exist
function Initialize-TestEnvironment {
    [CmdletBinding()]
    param()

    $paths = @(
        $script:TestConfig.TestResultsPath
        $script:TestConfig.CoverageOutputPath
    )

    foreach ($path in $paths) {
        if (-not (Test-Path $path)) {
            New-Item -ItemType Directory -Path $path -Force | Out-Null
        }
    }
}

# Mock Azure cmdlets for testing
function New-AzureMockContext {
    [CmdletBinding()]
    param(
        [string]$SubscriptionId = (New-Guid).ToString(),
        [string]$TenantId = (New-Guid).ToString(),
        [string]$AccountId = "testuser@example.com"
    )

    return @{
        Subscription = @{
            Id = $SubscriptionId
            Name = "Test Subscription"
            State = "Enabled"
        }
        Tenant = @{
            Id = $TenantId
            Name = "Test Tenant"
        }
        Account = @{
            Id = $AccountId
            Type = "User"
        }
    }
}

# Mock resource group
function New-MockResourceGroup {
    [CmdletBinding()]
    param(
        [string]$ResourceGroupName = "TestResourceGroup",
        [string]$Location = "EastUS"
    )

    return [PSCustomObject]@{
        ResourceGroupName = $ResourceGroupName
        Location = $Location
        ProvisioningState = "Succeeded"
        ResourceId = "/subscriptions/$(New-Guid)/resourceGroups/$ResourceGroupName"
        Tags = @{}
    }
}

# Mock virtual machine
function New-MockVirtualMachine {
    [CmdletBinding()]
    param(
        [string]$Name = "TestVM",
        [string]$ResourceGroupName = "TestResourceGroup",
        [string]$Location = "EastUS"
    )

    return [PSCustomObject]@{
        Name = $Name
        ResourceGroupName = $ResourceGroupName
        Location = $Location
        VmId = (New-Guid).ToString()
        ProvisioningState = "Succeeded"
        StatusCode = "OK"
        PowerState = "VM running"
        HardwareProfile = @{
            VmSize = "Standard_DS1_v2"
        }
        StorageProfile = @{
            ImageReference = @{
                Publisher = "MicrosoftWindowsServer"
                Offer = "WindowsServer"
                Sku = "2019-Datacenter"
                Version = "latest"
            }
        }
        OSProfile = @{
            ComputerName = $Name
            AdminUsername = "testadmin"
        }
        NetworkProfile = @{
            NetworkInterfaces = @(
                @{
                    Id = "/subscriptions/$(New-Guid)/resourceGroups/$ResourceGroupName/providers/Microsoft.Network/networkInterfaces/$Name-nic"
                }
            )
        }
    }
}

# Mock VM Scale Set
function New-MockVmScaleSet {
    [CmdletBinding()]
    param(
        [string]$Name = "TestScaleSet",
        [string]$ResourceGroupName = "TestResourceGroup",
        [string]$Location = "EastUS",
        [int]$Capacity = 2
    )

    return [PSCustomObject]@{
        Name = $Name
        ResourceGroupName = $ResourceGroupName
        Location = $Location
        Sku = @{
            Name = "Standard_DS1_v2"
            Tier = "Standard"
            Capacity = $Capacity
        }
        ProvisioningState = "Succeeded"
        UniqueId = (New-Guid).ToString()
        UpgradePolicy = @{
            Mode = "Automatic"
        }
        VirtualMachineProfile = @{
            OsProfile = @{
                ComputerNamePrefix = "$Name-"
                AdminUsername = "testadmin"
            }
            StorageProfile = @{
                ImageReference = @{
                    Publisher = "MicrosoftWindowsServer"
                    Offer = "WindowsServer"
                    Sku = "2019-Datacenter"
                    Version = "latest"
                }
            }
        }
    }
}

# Mock Storage Account
function New-MockStorageAccount {
    [CmdletBinding()]
    param(
        [string]$Name = "teststorage$(Get-Random -Maximum 9999)",
        [string]$ResourceGroupName = "TestResourceGroup",
        [string]$Location = "EastUS"
    )

    return [PSCustomObject]@{
        StorageAccountName = $Name
        ResourceGroupName = $ResourceGroupName
        Location = $Location
        Kind = "StorageV2"
        AccessTier = "Hot"
        ProvisioningState = "Succeeded"
        PrimaryEndpoints = @{
            Blob = "https://$Name.blob.core.windows.net/"
            File = "https://$Name.file.core.windows.net/"
            Queue = "https://$Name.queue.core.windows.net/"
            Table = "https://$Name.table.core.windows.net/"
        }
    }
}

# Mock App Service Plan
function New-MockAppServicePlan {
    [CmdletBinding()]
    param(
        [string]$Name = "TestAppServicePlan",
        [string]$ResourceGroupName = "TestResourceGroup",
        [string]$Location = "EastUS"
    )

    return [PSCustomObject]@{
        Name = $Name
        ResourceGroupName = $ResourceGroupName
        Location = $Location
        Sku = @{
            Name = "S1"
            Tier = "Standard"
            Size = "S1"
            Family = "S"
            Capacity = 1
        }
        Kind = "app"
        ProvisioningState = "Succeeded"
    }
}

# Mock Web App
function New-MockWebApp {
    [CmdletBinding()]
    param(
        [string]$Name = "TestWebApp",
        [string]$ResourceGroupName = "TestResourceGroup",
        [string]$Location = "EastUS"
    )

    return [PSCustomObject]@{
        Name = $Name
        ResourceGroupName = $ResourceGroupName
        Location = $Location
        State = "Running"
        HostNames = @("$Name.azurewebsites.net")
        RepositorySiteName = $Name
        UsageState = "Normal"
        Enabled = $true
        DefaultHostName = "$Name.azurewebsites.net"
        Kind = "app"
    }
}

# Helper function to test script parameters
function Test-ScriptParameters {
    [CmdletBinding()]
    param(
        [string]$ScriptPath,
        [hashtable]$Parameters = @{},
        [switch]$ValidateOnly
    )

    if (-not (Test-Path $ScriptPath)) {
        throw "Script not found: $ScriptPath"
    }

    $scriptInfo = Get-Command $ScriptPath -ErrorAction SilentlyContinue

    if ($scriptInfo -and $scriptInfo.Parameters) {
        $missingParams = @()
        $mandatoryParams = $scriptInfo.Parameters.Values | Where-Object { $_.Attributes.Mandatory -eq $true }

        foreach ($param in $mandatoryParams) {
            if (-not $Parameters.ContainsKey($param.Name)) {
                $missingParams += $param.Name
            }
        }

        if ($missingParams.Count -gt 0) {
            if ($ValidateOnly) {
                return $false
            } else {
                throw "Missing mandatory parameters: $($missingParams -join ', ')"
            }
        }
    }

    return $true
}

# Helper to capture script output
function Invoke-ScriptWithCapture {
    [CmdletBinding()]
    param(
        [string]$ScriptPath,
        [hashtable]$Parameters = @{}
    )

    $output = @{
        StandardOutput = @()
        ErrorOutput = @()
        WarningOutput = @()
        Success = $false
    }

    try {
        $output.StandardOutput = & $ScriptPath @Parameters 2>&1 |
            Where-Object { $_ -is [string] -or $_.GetType().Name -ne 'ErrorRecord' }
        $output.Success = $true
    }
    catch {
        $output.ErrorOutput += $_.Exception.Message
        $output.Success = $false
    }

    return $output
}

# Export functions
Export-ModuleMember -Function @(
    'Initialize-TestEnvironment'
    'New-AzureMockContext'
    'New-MockResourceGroup'
    'New-MockVirtualMachine'
    'New-MockVmScaleSet'
    'New-MockStorageAccount'
    'New-MockAppServicePlan'
    'New-MockWebApp'
    'Test-ScriptParameters'
    'Invoke-ScriptWithCapture'
) -Variable @('TestConfig')