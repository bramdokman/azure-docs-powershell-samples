# Test Helper Functions for Azure PowerShell Samples
# Provides mock data, validation functions, and test utilities

function Get-TestResourceGroupName {
    return "test-rg-$(Get-Random -Maximum 9999)"
}

function Get-TestLocation {
    return "East US"
}

function Get-TestSubscriptionId {
    return "12345678-1234-1234-1234-123456789abc"
}

function Get-TestAdminEmail {
    return "test@contoso.com"
}

function Mock-AzureContext {
    <#
    .SYNOPSIS
    Creates mock Azure context for testing
    #>
    [CmdletBinding()]
    param()

    Mock Select-AzSubscription {
        return @{
            Account = "test@contoso.com"
            Environment = "AzureCloud"
            Subscription = Get-TestSubscriptionId
            Tenant = "test-tenant-id"
        }
    }

    Mock Get-AzContext {
        return @{
            Account = @{ Id = "test@contoso.com" }
            Environment = @{ Name = "AzureCloud" }
            Subscription = @{ Id = Get-TestSubscriptionId }
            Tenant = @{ Id = "test-tenant-id" }
        }
    }
}

function Mock-ResourceGroup {
    <#
    .SYNOPSIS
    Creates mock for resource group operations
    #>
    Mock New-AzResourceGroup {
        param($Name, $Location)
        return @{
            ResourceGroupName = $Name
            Location = $Location
            ProvisioningState = "Succeeded"
            ResourceId = "/subscriptions/$(Get-TestSubscriptionId)/resourceGroups/$Name"
        }
    }

    Mock Get-AzResourceGroup {
        param($Name)
        return @{
            ResourceGroupName = $Name
            Location = Get-TestLocation
            ProvisioningState = "Succeeded"
        }
    }

    Mock Remove-AzResourceGroup {
        return $true
    }
}

function Mock-ApiManagement {
    <#
    .SYNOPSIS
    Creates mock for API Management operations
    #>
    Mock New-AzApiManagement {
        param($ResourceGroupName, $Name, $Location, $Organization, $AdminEmail, $Sku)
        return @{
            Name = $Name
            ResourceGroupName = $ResourceGroupName
            Location = $Location
            Sku = if ($Sku) { $Sku } else { "Developer" }
            Organization = $Organization
            AdminEmail = $AdminEmail
            ProvisioningState = "Succeeded"
            VirtualNetworkType = "None"
            Id = "/subscriptions/$(Get-TestSubscriptionId)/resourceGroups/$ResourceGroupName/providers/Microsoft.ApiManagement/service/$Name"
        }
    }

    Mock Get-AzApiManagementSsoToken {
        param($ResourceGroupName, $Name)
        return @{
            RedirectUri = "https://$Name.portal.azure-api.net/"
            SsoToken = "mock-sso-token-$(Get-Random)"
        }
    }

    Mock Remove-AzApiManagement {
        return $true
    }
}

function Mock-VirtualMachine {
    <#
    .SYNOPSIS
    Creates mock for Virtual Machine operations
    #>
    Mock New-AzVM {
        param($ResourceGroupName, $Name, $Location)
        return @{
            Name = $Name
            ResourceGroupName = $ResourceGroupName
            Location = $Location
            VmId = [Guid]::NewGuid().ToString()
            ProvisioningState = "Succeeded"
            StatusCode = "OK"
            HardwareProfile = @{ VmSize = "Standard_DS1_v2" }
            StorageProfile = @{
                OsDisk = @{ OsType = "Windows"; DiskSizeGB = 127 }
            }
        }
    }

    Mock Get-AzVM {
        param($ResourceGroupName, $Name)
        return @{
            Name = $Name
            ResourceGroupName = $ResourceGroupName
            Location = Get-TestLocation
            VmId = [Guid]::NewGuid().ToString()
            ProvisioningState = "Succeeded"
        }
    }

    Mock Remove-AzVM {
        return $true
    }
}

function Mock-Storage {
    <#
    .SYNOPSIS
    Creates mock for Storage operations
    #>
    Mock New-AzStorageAccount {
        param($ResourceGroupName, $Name, $Location, $SkuName)
        return @{
            StorageAccountName = $Name
            ResourceGroupName = $ResourceGroupName
            Location = $Location
            Sku = @{ Name = if ($SkuName) { $SkuName } else { "Standard_LRS" } }
            Kind = "StorageV2"
            ProvisioningState = "Succeeded"
            Id = "/subscriptions/$(Get-TestSubscriptionId)/resourceGroups/$ResourceGroupName/providers/Microsoft.Storage/storageAccounts/$Name"
        }
    }

    Mock Get-AzStorageAccount {
        param($ResourceGroupName, $Name)
        return @{
            StorageAccountName = $Name
            ResourceGroupName = $ResourceGroupName
            Location = Get-TestLocation
            ProvisioningState = "Succeeded"
        }
    }
}

function Mock-Disk {
    <#
    .SYNOPSIS
    Creates mock for Managed Disk operations
    #>
    Mock New-AzDiskConfig {
        param($AccountType, $Location, $CreateOption, $StorageAccountId, $SourceUri, $OsType)
        return @{
            AccountType = $AccountType
            Location = $Location
            CreateOption = $CreateOption
            SourceUri = $SourceUri
            OsType = $OsType
            DiskSizeGB = 128
        }
    }

    Mock New-AzDisk {
        param($Disk, $ResourceGroupName, $DiskName)
        return @{
            Name = $DiskName
            ResourceGroupName = $ResourceGroupName
            Location = $Disk.Location
            DiskSizeGB = $Disk.DiskSizeGB
            ProvisioningState = "Succeeded"
            DiskState = "Attached"
            Id = "/subscriptions/$(Get-TestSubscriptionId)/resourceGroups/$ResourceGroupName/providers/Microsoft.Compute/disks/$DiskName"
        }
    }
}

function Test-ScriptSyntax {
    <#
    .SYNOPSIS
    Tests PowerShell script syntax
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    try {
        $null = [System.Management.Automation.PSParser]::Tokenize(
            (Get-Content -Path $Path -Raw),
            [ref]$null
        )
        return $true
    }
    catch {
        return $false
    }
}

function Test-RequiredParameters {
    <#
    .SYNOPSIS
    Tests if a script has all required parameters defined
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,
        [string[]]$RequiredVariables
    )

    $content = Get-Content -Path $Path -Raw
    $missingVars = @()

    foreach ($var in $RequiredVariables) {
        if ($content -notmatch "\$$var\s*=") {
            $missingVars += $var
        }
    }

    return $missingVars.Count -eq 0
}

function Test-AzureCommandExists {
    <#
    .SYNOPSIS
    Tests if specific Azure PowerShell commands exist in a script
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,
        [string[]]$Commands
    )

    $content = Get-Content -Path $Path -Raw
    $foundCommands = @()

    foreach ($cmd in $Commands) {
        if ($content -match $cmd) {
            $foundCommands += $cmd
        }
    }

    return $foundCommands.Count -gt 0
}

# Export functions
Export-ModuleMember -Function @(
    'Get-TestResourceGroupName',
    'Get-TestLocation',
    'Get-TestSubscriptionId',
    'Get-TestAdminEmail',
    'Mock-AzureContext',
    'Mock-ResourceGroup',
    'Mock-ApiManagement',
    'Mock-VirtualMachine',
    'Mock-Storage',
    'Mock-Disk',
    'Test-ScriptSyntax',
    'Test-RequiredParameters',
    'Test-AzureCommandExists'
)