# Integration Tests for Azure PowerShell Samples
# These tests simulate end-to-end workflows

BeforeAll {
    # Import test helper module
    Import-Module "$PSScriptRoot/../Test-Helper.ps1" -Force

    # Import Pester module
    Import-Module Pester -Force

    # Set up test environment
    $script:testSubscriptionId = Get-TestSubscriptionId
    $script:testLocation = Get-TestLocation
    $script:timestamp = Get-Date -Format "yyyyMMddHHmmss"
}

Describe "End-to-End API Management Workflow" -Tags 'Integration', 'ApiManagement' {

    Context "Complete API Management service lifecycle" {
        BeforeAll {
            Mock-AzureContext
            Mock-ResourceGroup
            Mock-ApiManagement

            $script:integrationRgName = "int-test-rg-$($script:timestamp)"
            $script:integrationApimName = "apim-int-$($script:timestamp)"
        }

        It "Should complete full API Management provisioning workflow" {
            # Step 1: Set Azure context
            $contextResult = Select-AzSubscription -SubscriptionId $script:testSubscriptionId
            $contextResult | Should -Not -BeNullOrEmpty

            # Step 2: Create resource group
            $rgResult = New-AzResourceGroup -Name $script:integrationRgName -Location $script:testLocation
            $rgResult.ProvisioningState | Should -Be "Succeeded"

            # Step 3: Create API Management service
            $apimResult = New-AzApiManagement `
                -ResourceGroupName $script:integrationRgName `
                -Name $script:integrationApimName `
                -Location $script:testLocation `
                -Organization "Integration Test Org" `
                -AdminEmail "integrationtest@contoso.com"

            $apimResult | Should -Not -BeNullOrEmpty
            $apimResult.ProvisioningState | Should -Be "Succeeded"

            # Step 4: Get SSO token
            $ssoResult = Get-AzApiManagementSsoToken `
                -ResourceGroupName $script:integrationRgName `
                -Name $script:integrationApimName

            $ssoResult.SsoToken | Should -Not -BeNullOrEmpty

            # Step 5: Configure API (mock)
            Mock Import-AzApiManagementApi {
                return @{
                    ApiId = "test-api-1"
                    Name = "Test API"
                    Path = "test"
                    ImportSucceeded = $true
                }
            }

            $apiResult = Import-AzApiManagementApi -SpecificationFormat "openapi"
            $apiResult.ImportSucceeded | Should -Be $true

            # Step 6: Set up policies (mock)
            Mock Set-AzApiManagementPolicy {
                return @{ Applied = $true }
            }

            $policyResult = Set-AzApiManagementPolicy
            $policyResult.Applied | Should -Be $true

            # Step 7: Clean up (mock)
            Mock Remove-AzApiManagement { return $true }
            Mock Remove-AzResourceGroup { return $true }

            $cleanupApim = Remove-AzApiManagement
            $cleanupApim | Should -Be $true

            $cleanupRg = Remove-AzResourceGroup
            $cleanupRg | Should -Be $true
        }
    }
}

Describe "End-to-End Virtual Machine and Disk Workflow" -Tags 'Integration', 'VirtualMachine' {

    Context "Complete VM provisioning with managed disks" {
        BeforeAll {
            Mock-AzureContext
            Mock-ResourceGroup
            Mock-VirtualMachine
            Mock-Disk
            Mock-Storage

            $script:vmRgName = "vm-int-rg-$($script:timestamp)"
            $script:vmName = "vm-int-$($script:timestamp)"
            $script:diskName = "disk-int-$($script:timestamp)"
            $script:storageAccountName = "stgint$($script:timestamp.Substring(8))"
        }

        It "Should complete VM creation with managed disk workflow" {
            # Step 1: Set subscription context
            $contextResult = Select-AzSubscription -SubscriptionId $script:testSubscriptionId
            $contextResult | Should -Not -BeNullOrEmpty

            # Step 2: Create resource group
            $rgResult = New-AzResourceGroup -Name $script:vmRgName -Location $script:testLocation
            $rgResult.ProvisioningState | Should -Be "Succeeded"

            # Step 3: Create storage account (for VHD source)
            $storageResult = New-AzStorageAccount `
                -ResourceGroupName $script:vmRgName `
                -Name $script:storageAccountName `
                -Location $script:testLocation `
                -SkuName "Standard_LRS"

            $storageResult.ProvisioningState | Should -Be "Succeeded"

            # Step 4: Create managed disk from VHD
            $diskConfig = New-AzDiskConfig `
                -AccountType "Premium_LRS" `
                -Location $script:testLocation `
                -CreateOption "Import" `
                -SourceUri "https://$($script:storageAccountName).blob.core.windows.net/vhds/source.vhd"

            $diskResult = New-AzDisk `
                -Disk $diskConfig `
                -ResourceGroupName $script:vmRgName `
                -DiskName $script:diskName

            $diskResult.ProvisioningState | Should -Be "Succeeded"
            $diskResult.DiskState | Should -Be "Attached"

            # Step 5: Create VM
            $vmResult = New-AzVM `
                -ResourceGroupName $script:vmRgName `
                -Name $script:vmName `
                -Location $script:testLocation

            $vmResult.ProvisioningState | Should -Be "Succeeded"

            # Step 6: Attach disk to VM (mock)
            Mock Add-AzVMDataDisk {
                return @{
                    Name = $script:diskName
                    Attached = $true
                    VM = $script:vmName
                }
            }

            $attachResult = Add-AzVMDataDisk
            $attachResult.Attached | Should -Be $true

            # Step 7: Verify VM state
            $vm = Get-AzVM -ResourceGroupName $script:vmRgName -Name $script:vmName
            $vm | Should -Not -BeNullOrEmpty
            $vm.ProvisioningState | Should -Be "Succeeded"

            # Step 8: Clean up
            Mock Remove-AzVM { return $true }
            Mock Remove-AzDisk { return $true }
            Mock Remove-AzStorageAccount { return $true }
            Mock Remove-AzResourceGroup { return $true }

            Remove-AzVM | Should -Be $true
            Remove-AzDisk | Should -Be $true
            Remove-AzStorageAccount | Should -Be $true
            Remove-AzResourceGroup | Should -Be $true
        }
    }
}

Describe "Cross-Service Integration Tests" -Tags 'Integration', 'CrossService' {

    Context "API Management with Application Gateway integration" {
        BeforeAll {
            Mock-AzureContext
            Mock-ResourceGroup
            Mock-ApiManagement

            # Mock Application Gateway
            Mock New-AzApplicationGateway {
                return @{
                    Name = "appgw-test"
                    ProvisioningState = "Succeeded"
                    BackendAddressPools = @(
                        @{ Name = "apim-backend-pool" }
                    )
                }
            }
        }

        It "Should integrate API Management with Application Gateway" {
            # Create resource group
            $rgName = "cross-service-rg-$($script:timestamp)"
            $rg = New-AzResourceGroup -Name $rgName -Location $script:testLocation
            $rg.ProvisioningState | Should -Be "Succeeded"

            # Create API Management
            $apimName = "apim-cross-$($script:timestamp)"
            $apim = New-AzApiManagement `
                -ResourceGroupName $rgName `
                -Name $apimName `
                -Location $script:testLocation `
                -Organization "Cross Service Test" `
                -AdminEmail "cross@contoso.com"

            $apim.ProvisioningState | Should -Be "Succeeded"

            # Create Application Gateway with API Management backend
            $appGw = New-AzApplicationGateway
            $appGw.ProvisioningState | Should -Be "Succeeded"
            $appGw.BackendAddressPools | Should -Not -BeNullOrEmpty

            # Verify integration
            $appGw.BackendAddressPools[0].Name | Should -Be "apim-backend-pool"
        }
    }

    Context "Storage Account with Virtual Machine integration" {
        BeforeAll {
            Mock-AzureContext
            Mock-ResourceGroup
            Mock-VirtualMachine
            Mock-Storage
        }

        It "Should integrate Storage Account with Virtual Machine for diagnostics" {
            # Create resource group
            $rgName = "storage-vm-rg-$($script:timestamp)"
            $rg = New-AzResourceGroup -Name $rgName -Location $script:testLocation
            $rg.ProvisioningState | Should -Be "Succeeded"

            # Create storage account
            $storageAccountName = "diagstg$($script:timestamp.Substring(8))"
            $storage = New-AzStorageAccount `
                -ResourceGroupName $rgName `
                -Name $storageAccountName `
                -Location $script:testLocation `
                -SkuName "Standard_LRS"

            $storage.ProvisioningState | Should -Be "Succeeded"

            # Create VM with diagnostic storage
            Mock New-AzVM {
                param($ResourceGroupName, $Name, $Location, $DiagnosticsStorageAccount)
                return @{
                    Name = $Name
                    ResourceGroupName = $ResourceGroupName
                    Location = $Location
                    DiagnosticsStorage = $DiagnosticsStorageAccount
                    ProvisioningState = "Succeeded"
                }
            }

            $vmName = "vm-diag-$($script:timestamp)"
            $vm = New-AzVM `
                -ResourceGroupName $rgName `
                -Name $vmName `
                -Location $script:testLocation `
                -DiagnosticsStorageAccount $storageAccountName

            $vm.ProvisioningState | Should -Be "Succeeded"
            $vm.DiagnosticsStorage | Should -Be $storageAccountName
        }
    }
}

Describe "Error Recovery and Rollback Tests" -Tags 'Integration', 'ErrorHandling' {

    Context "When provisioning fails" {
        BeforeAll {
            Mock-AzureContext
        }

        It "Should handle and recover from resource group creation failure" {
            $attemptCount = 0
            $maxRetries = 3

            Mock New-AzResourceGroup {
                $script:attemptCount++
                if ($script:attemptCount -lt 3) {
                    throw "Temporary failure"
                }
                return @{
                    ResourceGroupName = "recovery-test-rg"
                    ProvisioningState = "Succeeded"
                }
            }

            # Retry logic
            $result = $null
            $retries = 0
            while ($retries -lt $maxRetries -and -not $result) {
                try {
                    $result = New-AzResourceGroup -Name "recovery-test-rg" -Location $script:testLocation
                } catch {
                    $retries++
                    if ($retries -eq $maxRetries) {
                        throw
                    }
                    Start-Sleep -Milliseconds 100
                }
            }

            $result.ProvisioningState | Should -Be "Succeeded"
            $script:attemptCount | Should -Be 3
        }

        It "Should rollback partial deployments on failure" {
            $resources = @()

            Mock New-AzResourceGroup {
                $resources += "ResourceGroup"
                return @{ ProvisioningState = "Succeeded" }
            }

            Mock New-AzStorageAccount {
                $resources += "StorageAccount"
                return @{ ProvisioningState = "Succeeded" }
            }

            Mock New-AzVM {
                $resources += "VirtualMachine"
                throw "VM creation failed"
            }

            Mock Remove-AzStorageAccount {
                $resources = $resources | Where-Object { $_ -ne "StorageAccount" }
                return $true
            }

            Mock Remove-AzResourceGroup {
                $resources = $resources | Where-Object { $_ -ne "ResourceGroup" }
                return $true
            }

            # Attempt deployment with rollback
            try {
                New-AzResourceGroup
                New-AzStorageAccount
                New-AzVM
            } catch {
                # Rollback on failure
                Remove-AzStorageAccount
                Remove-AzResourceGroup
            }

            $resources | Should -BeNullOrEmpty
        }
    }
}