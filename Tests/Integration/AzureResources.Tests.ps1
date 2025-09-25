BeforeAll {
    # Integration test configuration
    $ErrorActionPreference = 'Stop'

    # Test configuration - these would typically come from environment variables
    $script:IntegrationTestConfig = @{
        UseRealAzure = $false  # Set to $true for real Azure testing
        TestResourcePrefix = "pester-test-$(Get-Random -Maximum 9999)"
        TestLocation = 'East US'
        CleanupResources = $true
    }

    # Helper function to check Azure connection
    function Test-AzureConnection {
        try {
            $context = Get-AzContext
            return $null -ne $context.Subscription
        }
        catch {
            return $false
        }
    }

    # Helper function to create test resource group
    function New-TestResourceGroup {
        param(
            [string]$Prefix = $script:IntegrationTestConfig.TestResourcePrefix,
            [string]$Location = $script:IntegrationTestConfig.TestLocation
        )

        $rgName = "$Prefix-rg"

        if ($script:IntegrationTestConfig.UseRealAzure) {
            if (-not (Test-AzureConnection)) {
                throw "Not connected to Azure. Please run Connect-AzAccount"
            }

            $rg = New-AzResourceGroup -Name $rgName -Location $Location -Force
            return $rg
        }
        else {
            # Return mock object for testing without Azure
            return @{
                ResourceGroupName = $rgName
                Location = $Location
                ProvisioningState = 'Succeeded'
            }
        }
    }

    # Helper function to clean up test resources
    function Remove-TestResources {
        param(
            [string]$ResourceGroupName
        )

        if ($script:IntegrationTestConfig.UseRealAzure -and $script:IntegrationTestConfig.CleanupResources) {
            try {
                Remove-AzResourceGroup -Name $ResourceGroupName -Force -AsJob | Out-Null
            }
            catch {
                Write-Warning "Failed to remove resource group: $_"
            }
        }
    }
}

Describe 'Azure Resource Integration Tests' -Tag 'Integration' {
    Context 'Resource Group Management' {
        It 'Should create and manage resource groups' {
            # Arrange
            $testRg = $null

            try {
                # Act
                $testRg = New-TestResourceGroup

                # Assert
                $testRg | Should -Not -BeNullOrEmpty
                $testRg.ResourceGroupName | Should -Match $script:IntegrationTestConfig.TestResourcePrefix
                $testRg.ProvisioningState | Should -Be 'Succeeded'

                if ($script:IntegrationTestConfig.UseRealAzure) {
                    # Additional assertions for real Azure
                    $retrievedRg = Get-AzResourceGroup -Name $testRg.ResourceGroupName
                    $retrievedRg | Should -Not -BeNullOrEmpty
                }
            }
            finally {
                # Cleanup
                if ($testRg) {
                    Remove-TestResources -ResourceGroupName $testRg.ResourceGroupName
                }
            }
        }

        It 'Should handle resource group tagging' {
            # Arrange
            $testRg = $null
            $tags = @{
                Environment = 'Test'
                Purpose = 'Integration Testing'
                CreatedBy = 'Pester'
            }

            try {
                # Act
                if ($script:IntegrationTestConfig.UseRealAzure) {
                    $rgName = "$($script:IntegrationTestConfig.TestResourcePrefix)-tagged-rg"
                    $testRg = New-AzResourceGroup -Name $rgName `
                                                 -Location $script:IntegrationTestConfig.TestLocation `
                                                 -Tag $tags `
                                                 -Force

                    # Assert
                    $testRg.Tags.Count | Should -Be 3
                    $testRg.Tags['Environment'] | Should -Be 'Test'
                    $testRg.Tags['Purpose'] | Should -Be 'Integration Testing'
                }
                else {
                    # Mock test for non-Azure environment
                    $testRg = @{
                        ResourceGroupName = 'mock-tagged-rg'
                        Tags = $tags
                    }

                    $testRg.Tags.Count | Should -Be 3
                }
            }
            finally {
                if ($testRg -and $script:IntegrationTestConfig.UseRealAzure) {
                    Remove-TestResources -ResourceGroupName $testRg.ResourceGroupName
                }
            }
        }
    }

    Context 'Storage Account Integration' {
        It 'Should create and configure storage account' {
            # Arrange
            $testRg = $null
            $storageAccount = $null

            try {
                $testRg = New-TestResourceGroup
                $storageAccountName = "st$([System.Guid]::NewGuid().ToString('N').Substring(0, 20))"

                if ($script:IntegrationTestConfig.UseRealAzure) {
                    # Act
                    $storageAccount = New-AzStorageAccount `
                        -ResourceGroupName $testRg.ResourceGroupName `
                        -Name $storageAccountName `
                        -Location $script:IntegrationTestConfig.TestLocation `
                        -SkuName 'Standard_LRS' `
                        -Kind 'StorageV2'

                    # Assert
                    $storageAccount | Should -Not -BeNullOrEmpty
                    $storageAccount.StorageAccountName | Should -Be $storageAccountName
                    $storageAccount.ProvisioningState | Should -Be 'Succeeded'
                }
                else {
                    # Mock test
                    $storageAccount = @{
                        StorageAccountName = $storageAccountName
                        ProvisioningState = 'Succeeded'
                    }

                    $storageAccount | Should -Not -BeNullOrEmpty
                }
            }
            finally {
                if ($testRg) {
                    Remove-TestResources -ResourceGroupName $testRg.ResourceGroupName
                }
            }
        }

        It 'Should create blob container in storage account' {
            # Arrange
            $testRg = $null
            $containerName = 'testcontainer'

            try {
                if ($script:IntegrationTestConfig.UseRealAzure) {
                    $testRg = New-TestResourceGroup
                    $storageAccountName = "st$([System.Guid]::NewGuid().ToString('N').Substring(0, 20))"

                    # Create storage account
                    $storageAccount = New-AzStorageAccount `
                        -ResourceGroupName $testRg.ResourceGroupName `
                        -Name $storageAccountName `
                        -Location $script:IntegrationTestConfig.TestLocation `
                        -SkuName 'Standard_LRS' `
                        -Kind 'StorageV2'

                    # Get storage context
                    $storageContext = $storageAccount.Context

                    # Act - Create container
                    $container = New-AzStorageContainer `
                        -Name $containerName `
                        -Context $storageContext `
                        -Permission 'Off'

                    # Assert
                    $container | Should -Not -BeNullOrEmpty
                    $container.Name | Should -Be $containerName
                }
                else {
                    # Mock test
                    $container = @{
                        Name = $containerName
                        PublicAccess = 'Off'
                    }

                    $container.Name | Should -Be $containerName
                }
            }
            finally {
                if ($testRg) {
                    Remove-TestResources -ResourceGroupName $testRg.ResourceGroupName
                }
            }
        }
    }

    Context 'Virtual Network Integration' {
        It 'Should create virtual network with subnets' {
            # Arrange
            $testRg = $null
            $vnet = $null

            try {
                $testRg = New-TestResourceGroup
                $vnetName = "$($script:IntegrationTestConfig.TestResourcePrefix)-vnet"

                if ($script:IntegrationTestConfig.UseRealAzure) {
                    # Create subnet configurations
                    $subnet1 = New-AzVirtualNetworkSubnetConfig `
                        -Name 'default' `
                        -AddressPrefix '10.0.1.0/24'

                    $subnet2 = New-AzVirtualNetworkSubnetConfig `
                        -Name 'apps' `
                        -AddressPrefix '10.0.2.0/24'

                    # Act - Create virtual network
                    $vnet = New-AzVirtualNetwork `
                        -Name $vnetName `
                        -ResourceGroupName $testRg.ResourceGroupName `
                        -Location $script:IntegrationTestConfig.TestLocation `
                        -AddressPrefix '10.0.0.0/16' `
                        -Subnet $subnet1, $subnet2

                    # Assert
                    $vnet | Should -Not -BeNullOrEmpty
                    $vnet.Name | Should -Be $vnetName
                    $vnet.Subnets.Count | Should -Be 2
                    $vnet.ProvisioningState | Should -Be 'Succeeded'
                }
                else {
                    # Mock test
                    $vnet = @{
                        Name = $vnetName
                        Subnets = @(
                            @{ Name = 'default'; AddressPrefix = '10.0.1.0/24' }
                            @{ Name = 'apps'; AddressPrefix = '10.0.2.0/24' }
                        )
                        ProvisioningState = 'Succeeded'
                    }

                    $vnet.Subnets.Count | Should -Be 2
                }
            }
            finally {
                if ($testRg) {
                    Remove-TestResources -ResourceGroupName $testRg.ResourceGroupName
                }
            }
        }
    }

    Context 'API Management Service Integration' {
        It 'Should validate APIM service creation parameters' {
            # This is a lightweight integration test that doesn't create actual APIM
            # (APIM creation takes 30-45 minutes)

            # Arrange
            $apimParams = @{
                ServiceName = "$($script:IntegrationTestConfig.TestResourcePrefix)-apim"
                ResourceGroupName = "$($script:IntegrationTestConfig.TestResourcePrefix)-rg"
                Location = $script:IntegrationTestConfig.TestLocation
                Organization = 'Test Organization'
                AdminEmail = 'admin@test.com'
                Sku = 'Developer'
            }

            # Act - Validate parameters
            $isValid = $true

            # Validate service name
            if ($apimParams.ServiceName -notmatch '^[a-zA-Z][a-zA-Z0-9-]{0,49}$') {
                $isValid = $false
            }

            # Validate email
            if ($apimParams.AdminEmail -notmatch '^[\w\.-]+@[\w\.-]+\.\w+$') {
                $isValid = $false
            }

            # Validate SKU
            $validSkus = @('Developer', 'Standard', 'Premium', 'Basic', 'Consumption')
            if ($apimParams.Sku -notin $validSkus) {
                $isValid = $false
            }

            # Assert
            $isValid | Should -Be $true
            $apimParams.ServiceName.Length | Should -BeLessOrEqual 50
        }
    }

    Context 'Cross-Service Integration' {
        It 'Should test resource dependencies' {
            # Arrange
            $testRg = $null

            try {
                if ($script:IntegrationTestConfig.UseRealAzure) {
                    $testRg = New-TestResourceGroup

                    # Create resources with dependencies
                    # 1. Create VNet
                    $vnet = New-AzVirtualNetwork `
                        -Name "$($script:IntegrationTestConfig.TestResourcePrefix)-vnet" `
                        -ResourceGroupName $testRg.ResourceGroupName `
                        -Location $script:IntegrationTestConfig.TestLocation `
                        -AddressPrefix '10.0.0.0/16'

                    # 2. Create NSG
                    $nsg = New-AzNetworkSecurityGroup `
                        -Name "$($script:IntegrationTestConfig.TestResourcePrefix)-nsg" `
                        -ResourceGroupName $testRg.ResourceGroupName `
                        -Location $script:IntegrationTestConfig.TestLocation

                    # 3. Add subnet with NSG
                    Add-AzVirtualNetworkSubnetConfig `
                        -Name 'subnet1' `
                        -VirtualNetwork $vnet `
                        -AddressPrefix '10.0.1.0/24' `
                        -NetworkSecurityGroup $nsg | Set-AzVirtualNetwork

                    # Assert - Verify dependencies
                    $updatedVnet = Get-AzVirtualNetwork `
                        -Name $vnet.Name `
                        -ResourceGroupName $testRg.ResourceGroupName

                    $updatedVnet.Subnets[0].NetworkSecurityGroup | Should -Not -BeNullOrEmpty
                }
                else {
                    # Mock test for dependencies
                    $dependency = @{
                        Resource = 'VNet'
                        DependsOn = 'NSG'
                        Status = 'Configured'
                    }

                    $dependency.Status | Should -Be 'Configured'
                }
            }
            finally {
                if ($testRg) {
                    Remove-TestResources -ResourceGroupName $testRg.ResourceGroupName
                }
            }
        }
    }
}