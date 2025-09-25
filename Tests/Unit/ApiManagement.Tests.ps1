BeforeAll {
    # Import required modules and set up test environment
    $ErrorActionPreference = 'Stop'

    # Mock Azure cmdlets to prevent actual Azure calls during testing
    function Mock-AzureCommands {
        Mock Select-AzSubscription {
            return @{ SubscriptionId = 'test-subscription-id' }
        }

        Mock New-AzResourceGroup {
            return @{
                ResourceGroupName = $ResourceGroupName
                Location = $Location
                ProvisioningState = 'Succeeded'
            }
        }

        Mock New-AzApiManagement {
            return @{
                Name = $Name
                ResourceGroupName = $ResourceGroupName
                Location = $Location
                Organization = $Organization
                AdminEmail = $AdminEmail
                Sku = 'Developer'
                ProvisioningState = 'Succeeded'
            }
        }

        Mock Get-AzApiManagementSsoToken {
            return @{
                SsoUrl = "https://test-apim.portal.azure-api.net/signin-sso?token=test-token"
            }
        }

        Mock Remove-AzResourceGroup {
            return $true
        }

        Mock Get-AzApiManagement {
            return @{
                Name = $Name
                ResourceGroupName = $ResourceGroupName
                ProvisioningState = 'Succeeded'
            }
        }
    }
}

Describe 'API Management Service Tests' -Tag 'Unit' {
    BeforeAll {
        Mock-AzureCommands
    }

    Context 'Create API Management Service' {
        It 'Should create APIM service with valid parameters' {
            # Arrange
            $subscriptionId = 'test-subscription-id'
            $apimServiceName = 'test-apim-service'
            $resourceGroupName = 'test-rg'
            $location = 'East US'
            $organisation = 'TestOrg'
            $adminEmail = 'admin@test.com'

            # Act
            $result = New-AzApiManagement -ResourceGroupName $resourceGroupName `
                                        -Name $apimServiceName `
                                        -Location $location `
                                        -Organization $organisation `
                                        -AdminEmail $adminEmail

            # Assert
            $result | Should -Not -BeNullOrEmpty
            $result.Name | Should -Be $apimServiceName
            $result.ProvisioningState | Should -Be 'Succeeded'
        }

        It 'Should handle missing subscription ID gracefully' {
            # Arrange
            $subscriptionId = $null

            # Act & Assert
            { Select-AzSubscription -SubscriptionId $subscriptionId } | Should -Not -Throw
        }

        It 'Should validate email format' {
            # Arrange
            $invalidEmail = 'not-an-email'

            # Act & Assert
            Mock New-AzApiManagement { throw "Invalid email format" } -ParameterFilter {
                $AdminEmail -eq $invalidEmail
            }

            { New-AzApiManagement -ResourceGroupName 'test-rg' `
                                 -Name 'test-apim' `
                                 -Location 'East US' `
                                 -Organization 'TestOrg' `
                                 -AdminEmail $invalidEmail } | Should -Throw
        }
    }

    Context 'API Management Service Edge Cases' {
        It 'Should handle special characters in service name' {
            # Arrange
            Mock New-AzApiManagement {
                if ($Name -match '[^a-zA-Z0-9-]') {
                    throw "Invalid service name format"
                }
                return @{ Name = $Name }
            }

            # Act & Assert
            { New-AzApiManagement -Name 'test_apim!' `
                                -ResourceGroupName 'test-rg' `
                                -Location 'East US' `
                                -Organization 'TestOrg' `
                                -AdminEmail 'admin@test.com' } | Should -Throw
        }

        It 'Should handle extremely long service names' {
            # Arrange
            $longName = 'a' * 51  # Azure limit is 50 characters
            Mock New-AzApiManagement {
                if ($Name.Length -gt 50) {
                    throw "Service name too long"
                }
                return @{ Name = $Name }
            }

            # Act & Assert
            { New-AzApiManagement -Name $longName `
                                -ResourceGroupName 'test-rg' `
                                -Location 'East US' `
                                -Organization 'TestOrg' `
                                -AdminEmail 'admin@test.com' } | Should -Throw
        }

        It 'Should handle unsupported Azure locations' {
            # Arrange
            Mock New-AzApiManagement {
                $supportedLocations = @('East US', 'West US', 'North Europe', 'West Europe', 'Japan East')
                if ($Location -notin $supportedLocations) {
                    throw "Location not supported for API Management"
                }
                return @{ Location = $Location }
            }

            # Act & Assert
            { New-AzApiManagement -Name 'test-apim' `
                                -ResourceGroupName 'test-rg' `
                                -Location 'Invalid Location' `
                                -Organization 'TestOrg' `
                                -AdminEmail 'admin@test.com' } | Should -Throw
        }
    }

    Context 'Resource Group Operations' {
        It 'Should create resource group before APIM service' {
            # Arrange
            $resourceGroupName = 'test-rg-new'
            $location = 'East US'

            # Act
            $rgResult = New-AzResourceGroup -Name $resourceGroupName -Location $location

            # Assert
            $rgResult | Should -Not -BeNullOrEmpty
            $rgResult.ResourceGroupName | Should -Be $resourceGroupName
            $rgResult.ProvisioningState | Should -Be 'Succeeded'
        }

        It 'Should handle existing resource group' {
            # Arrange
            Mock New-AzResourceGroup {
                throw "Resource group already exists"
            }
            Mock Get-AzResourceGroup {
                return @{ ResourceGroupName = $Name }
            }

            # Act & Assert
            $existingRg = Get-AzResourceGroup -Name 'existing-rg'
            $existingRg | Should -Not -BeNullOrEmpty
        }
    }

    Context 'SSO Token Generation' {
        It 'Should generate SSO token for existing APIM service' {
            # Arrange
            $resourceGroupName = 'test-rg'
            $apimServiceName = 'test-apim'

            # Act
            $token = Get-AzApiManagementSsoToken -ResourceGroupName $resourceGroupName `
                                                -Name $apimServiceName

            # Assert
            $token | Should -Not -BeNullOrEmpty
            $token.SsoUrl | Should -Match 'https://.+'
        }

        It 'Should fail for non-existent APIM service' {
            # Arrange
            Mock Get-AzApiManagementSsoToken {
                throw "API Management service not found"
            }

            # Act & Assert
            { Get-AzApiManagementSsoToken -ResourceGroupName 'non-existent-rg' `
                                         -Name 'non-existent-apim' } | Should -Throw
        }
    }
}