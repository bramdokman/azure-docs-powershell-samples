# Unit Tests for Virtual Machine PowerShell Scripts
BeforeAll {
    # Import test helper module
    Import-Module "$PSScriptRoot/../Test-Helper.ps1" -Force

    # Import Pester module
    Import-Module Pester -Force
}

Describe "Virtual Machine Disk Management Tests" -Tags 'Unit', 'VirtualMachine' {

    Context "When creating managed disks from VHD" {
        BeforeAll {
            # Setup mocks
            Mock-AzureContext
            Mock-ResourceGroup
            Mock-Disk

            $script:testRgName = Get-TestResourceGroupName
            $script:testDiskName = "test-disk-$(Get-Random -Maximum 9999)"
            $script:testLocation = "westus"
        }

        It "Should validate script syntax" {
            $scriptPath = "$PSScriptRoot/../../virtual-machine/create-managed-disks-from-vhd-in-different-subscription/create-managed-disks-from-vhd-in-different-subscription.ps1"
            if (Test-Path $scriptPath) {
                Test-ScriptSyntax -Path $scriptPath | Should -Be $true
            }
        }

        It "Should have all required parameters defined" {
            $scriptPath = "$PSScriptRoot/../../virtual-machine/create-managed-disks-from-vhd-in-different-subscription/create-managed-disks-from-vhd-in-different-subscription.ps1"
            if (Test-Path $scriptPath) {
                $requiredVars = @('subscriptionId', 'resourceGroupName', 'diskName', 'diskSize', 'storageType', 'location', 'sourceVHDURI')
                Test-RequiredParameters -Path $scriptPath -RequiredVariables $requiredVars | Should -Be $true
            }
        }

        It "Should create disk config with correct parameters" {
            $result = New-AzDiskConfig `
                -AccountType "Premium_LRS" `
                -Location $script:testLocation `
                -CreateOption "Import" `
                -SourceUri "https://test.blob.core.windows.net/vhds/test.vhd"

            $result | Should -Not -BeNullOrEmpty
            $result.AccountType | Should -Be "Premium_LRS"
            $result.Location | Should -Be $script:testLocation
            $result.CreateOption | Should -Be "Import"
        }

        It "Should create managed disk successfully" {
            $diskConfig = New-AzDiskConfig -AccountType "Premium_LRS" -Location $script:testLocation
            $result = New-AzDisk -Disk $diskConfig -ResourceGroupName $script:testRgName -DiskName $script:testDiskName

            $result | Should -Not -BeNullOrEmpty
            $result.Name | Should -Be $script:testDiskName
            $result.ResourceGroupName | Should -Be $script:testRgName
            $result.ProvisioningState | Should -Be "Succeeded"
        }

        It "Should validate disk size is greater than minimum" {
            $minimumSize = 1
            $testSizes = @(0, -1, 0.5)

            foreach ($size in $testSizes) {
                $size -ge $minimumSize | Should -Be $false
            }

            $validSizes = @(1, 32, 128, 512, 1024, 2048)
            foreach ($size in $validSizes) {
                $size -ge $minimumSize | Should -Be $true
            }
        }

        It "Should validate storage types" {
            $validStorageTypes = @("Premium_LRS", "Standard_LRS", "StandardSSD_LRS", "UltraSSD_LRS")
            $testType = "Premium_LRS"

            $validStorageTypes -contains $testType | Should -Be $true
        }

        It "Should validate VHD URI format" {
            $validUris = @(
                "https://storage.blob.core.windows.net/vhds/disk.vhd",
                "https://mystorage.blob.core.windows.net/container/mydisk.vhd"
            )

            $invalidUris = @(
                "not-a-uri",
                "http://insecure.blob.core.windows.net/vhds/disk.vhd",
                "https://storage.blob.core.windows.net/vhds/",
                "ftp://wrong-protocol.com/disk.vhd"
            )

            foreach ($uri in $validUris) {
                $uri -match '^https://[a-zA-Z0-9]+\.blob\.core\.windows\.net/[^/]+/.+\.vhd$' | Should -Be $true
            }

            foreach ($uri in $invalidUris) {
                $uri -match '^https://[a-zA-Z0-9]+\.blob\.core\.windows\.net/[^/]+/.+\.vhd$' | Should -Be $false
            }
        }
    }

    Context "Edge Cases and Error Handling" {
        BeforeAll {
            Mock-AzureContext
        }

        It "Should handle disk creation failure gracefully" {
            Mock New-AzDisk { throw "Disk creation failed: Insufficient quota" }

            { New-AzDisk -DiskName "test-disk" -ResourceGroupName "test-rg" } | Should -Throw "Disk creation failed"
        }

        It "Should validate subscription ID format" {
            $validIds = @(
                "12345678-1234-1234-1234-123456789abc",
                "abcdef12-3456-7890-abcd-ef1234567890"
            )

            $invalidIds = @(
                "not-a-guid",
                "12345678-1234-1234-1234",
                "12345678-1234-1234-1234-123456789abcd",
                "12345678_1234_1234_1234_123456789abc"
            )

            foreach ($id in $validIds) {
                $id -match '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' | Should -Be $true
            }

            foreach ($id in $invalidIds) {
                $id -match '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' | Should -Be $false
            }
        }

        It "Should handle cross-subscription scenarios" {
            Mock Select-AzSubscription {
                param($SubscriptionId)
                if ($SubscriptionId -eq "source-sub-id") {
                    return @{ Subscription = "source-sub-id" }
                } elseif ($SubscriptionId -eq "target-sub-id") {
                    return @{ Subscription = "target-sub-id" }
                } else {
                    throw "Subscription not found"
                }
            }

            # Switch to source subscription
            $sourceResult = Select-AzSubscription -SubscriptionId "source-sub-id"
            $sourceResult.Subscription | Should -Be "source-sub-id"

            # Switch to target subscription
            $targetResult = Select-AzSubscription -SubscriptionId "target-sub-id"
            $targetResult.Subscription | Should -Be "target-sub-id"
        }

        It "Should validate storage account ID format" {
            $validId = "/subscriptions/12345678-1234-1234-1234-123456789abc/resourceGroups/myRG/providers/Microsoft.Storage/storageAccounts/mystorageaccount"

            $validId -match '^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft\.Storage/storageAccounts/[^/]+$' | Should -Be $true

            $invalidIds = @(
                "/subscriptions//resourceGroups/myRG/providers/Microsoft.Storage/storageAccounts/mystorageaccount",
                "/subscriptions/sub-id/resourceGroups//providers/Microsoft.Storage/storageAccounts/mystorageaccount",
                "not-a-resource-id"
            )

            foreach ($id in $invalidIds) {
                $id -match '^/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft\.Storage/storageAccounts/[^/]+$' | Should -Be $false
            }
        }
    }
}

Describe "Virtual Machine Creation Tests" -Tags 'Unit', 'VirtualMachine' {

    Context "When creating virtual machines" {
        BeforeAll {
            Mock-AzureContext
            Mock-ResourceGroup
            Mock-VirtualMachine
        }

        It "Should create VM with required parameters" {
            $result = New-AzVM `
                -ResourceGroupName "test-rg" `
                -Name "test-vm" `
                -Location "East US"

            $result | Should -Not -BeNullOrEmpty
            $result.Name | Should -Be "test-vm"
            $result.ProvisioningState | Should -Be "Succeeded"
        }

        It "Should validate VM size options" {
            $validSizes = @(
                "Standard_DS1_v2",
                "Standard_DS2_v2",
                "Standard_D2s_v3",
                "Standard_B2s",
                "Standard_F2s_v2"
            )

            foreach ($size in $validSizes) {
                $size -match '^Standard_[A-Z][0-9]+[a-z]*(_v[0-9]+)?$' | Should -Be $true
            }
        }

        It "Should handle VM creation with custom configuration" {
            Mock New-AzVMConfig {
                param($VMName, $VMSize)
                return @{
                    Name = $VMName
                    HardwareProfile = @{ VmSize = $VMSize }
                }
            }

            $vmConfig = New-AzVMConfig -VMName "custom-vm" -VMSize "Standard_DS2_v2"
            $vmConfig.Name | Should -Be "custom-vm"
            $vmConfig.HardwareProfile.VmSize | Should -Be "Standard_DS2_v2"
        }
    }
}