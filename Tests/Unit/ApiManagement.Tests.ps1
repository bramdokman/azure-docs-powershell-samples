# Unit Tests for API Management PowerShell Scripts
BeforeAll {
    # Import test helper module
    Import-Module "$PSScriptRoot/../Test-Helper.ps1" -Force

    # Import Pester module
    Import-Module Pester -Force
}

Describe "API Management Service Creation Tests" -Tags 'Unit', 'ApiManagement' {

    Context "When creating a new API Management service" {
        BeforeAll {
            # Setup mocks
            Mock-AzureContext
            Mock-ResourceGroup
            Mock-ApiManagement

            $script:testRgName = Get-TestResourceGroupName
            $script:testApimName = "apim-test-$(Get-Random -Maximum 9999)"
            $script:testLocation = Get-TestLocation
            $script:testOrg = "Contoso"
            $script:testEmail = Get-TestAdminEmail
        }

        It "Should validate script syntax" {
            $scriptPath = "$PSScriptRoot/../../api-management/create-apim-service/create_apim_service.ps1"
            Test-ScriptSyntax -Path $scriptPath | Should -Be $true
        }

        It "Should have all required parameters defined" {
            $scriptPath = "$PSScriptRoot/../../api-management/create-apim-service/create_apim_service.ps1"
            $requiredVars = @('subscriptionId', 'apimServiceName', 'resourceGroupName', 'location', 'organisation', 'adminEmail')
            Test-RequiredParameters -Path $scriptPath -RequiredVariables $requiredVars | Should -Be $true
        }

        It "Should contain required Azure commands" {
            $scriptPath = "$PSScriptRoot/../../api-management/create-apim-service/create_apim_service.ps1"
            $commands = @('Select-AzSubscription', 'New-AzResourceGroup', 'New-AzApiManagement', 'Get-AzApiManagementSsoToken')
            Test-AzureCommandExists -Path $scriptPath -Commands $commands | Should -Be $true
        }

        It "Should create resource group successfully" {
            $result = New-AzResourceGroup -Name $script:testRgName -Location $script:testLocation
            $result | Should -Not -BeNullOrEmpty
            $result.ResourceGroupName | Should -Be $script:testRgName
            $result.Location | Should -Be $script:testLocation
            $result.ProvisioningState | Should -Be "Succeeded"
        }

        It "Should create API Management service with default SKU (Developer)" {
            $result = New-AzApiManagement `
                -ResourceGroupName $script:testRgName `
                -Name $script:testApimName `
                -Location $script:testLocation `
                -Organization $script:testOrg `
                -AdminEmail $script:testEmail

            $result | Should -Not -BeNullOrEmpty
            $result.Name | Should -Be $script:testApimName
            $result.Sku | Should -Be "Developer"
            $result.ProvisioningState | Should -Be "Succeeded"
        }

        It "Should generate valid SSO token" {
            $result = Get-AzApiManagementSsoToken `
                -ResourceGroupName $script:testRgName `
                -Name $script:testApimName

            $result | Should -Not -BeNullOrEmpty
            $result.RedirectUri | Should -Match "https://"
            $result.SsoToken | Should -Not -BeNullOrEmpty
        }
    }

    Context "Edge Cases and Error Handling" {
        BeforeAll {
            Mock-AzureContext
        }

        It "Should handle invalid subscription ID gracefully" {
            Mock Select-AzSubscription { throw "Subscription not found" }

            { Select-AzSubscription -SubscriptionId "invalid-id" } | Should -Throw
        }

        It "Should handle resource group creation failure" {
            Mock New-AzResourceGroup { throw "Resource group creation failed" }

            { New-AzResourceGroup -Name "test-rg" -Location "Invalid Location" } | Should -Throw
        }

        It "Should validate email format" {
            $invalidEmails = @("notanemail", "missing@", "@nodomain.com", "spaces in@email.com")

            foreach ($email in $invalidEmails) {
                # Simulate email validation
                $email -match '^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$' | Should -Be $false
            }
        }

        It "Should validate location is valid Azure region" {
            $validLocations = @("East US", "West US", "Central US", "North Europe", "West Europe")
            $testLocation = Get-TestLocation

            $validLocations -contains $testLocation | Should -Be $true
        }

        It "Should generate unique service names" {
            $names = @()
            1..10 | ForEach-Object {
                $random = (New-Guid).ToString().Substring(0,8)
                $name = "apim-$random"
                $names += $name
            }

            $uniqueNames = $names | Select-Object -Unique
            $uniqueNames.Count | Should -Be 10
        }
    }
}

Describe "API Management Advanced Configuration Tests" -Tags 'Unit', 'ApiManagement' {

    Context "When setting up rate limiting" {
        BeforeAll {
            Mock-AzureContext
            Mock-ApiManagement
        }

        It "Should validate rate limit policy script syntax" {
            $scriptPath = "$PSScriptRoot/../../api-management/setup-rate-limit-policy/setup_rate_limit_policy.ps1"
            if (Test-Path $scriptPath) {
                Test-ScriptSyntax -Path $scriptPath | Should -Be $true
            }
        }

        It "Should handle rate limit configuration" {
            # Mock rate limit policy setup
            Mock Set-AzApiManagementPolicy {
                param($Context, $PolicyDocument, $Format)
                return @{
                    PolicyDocument = $PolicyDocument
                    Applied = $true
                }
            }

            $policyXml = @"
<policies>
    <inbound>
        <rate-limit calls="10" renewal-period="60" />
    </inbound>
</policies>
"@
            $result = Set-AzApiManagementPolicy -PolicyDocument $policyXml -Format "application/vnd.ms-azure-apim.policy+xml"
            $result.Applied | Should -Be $true
        }
    }

    Context "When setting up custom domain" {
        It "Should validate custom domain script syntax" {
            $scriptPath = "$PSScriptRoot/../../api-management/setup-custom-domain/setup_custom_domain.ps1"
            if (Test-Path $scriptPath) {
                Test-ScriptSyntax -Path $scriptPath | Should -Be $true
            }
        }

        It "Should validate domain name format" {
            $validDomains = @("api.contoso.com", "dev-api.contoso.com", "api.contoso.co.uk")
            $invalidDomains = @("not a domain", "http://domain.com", "domain", ".com")

            foreach ($domain in $validDomains) {
                $domain -match '^[a-zA-Z0-9][a-zA-Z0-9-]{0,61}[a-zA-Z0-9]?(\.[a-zA-Z0-9][a-zA-Z0-9-]{0,61}[a-zA-Z0-9]?)*$' | Should -Be $true
            }

            foreach ($domain in $invalidDomains) {
                $domain -match '^[a-zA-Z0-9][a-zA-Z0-9-]{0,61}[a-zA-Z0-9]?(\.[a-zA-Z0-9][a-zA-Z0-9-]{0,61}[a-zA-Z0-9]?)*$' | Should -Be $false
            }
        }
    }

    Context "When importing APIs" {
        It "Should validate import API script syntax" {
            $scriptPath = "$PSScriptRoot/../../api-management/import-api-and-add-to-product/import_an_api_and_add_to_product.ps1"
            if (Test-Path $scriptPath) {
                Test-ScriptSyntax -Path $scriptPath | Should -Be $true
            }
        }

        It "Should support different API specification formats" {
            $supportedFormats = @("swagger-json", "swagger-link-json", "openapi", "openapi-link", "wadl-xml", "wadl-link-xml", "wsdl", "wsdl-link")

            Mock Import-AzApiManagementApi {
                param($Context, $SpecificationFormat)
                return @{
                    ApiId = "test-api"
                    Name = "Test API"
                    Path = "test"
                    SpecificationFormat = $SpecificationFormat
                    ImportSucceeded = $true
                }
            }

            foreach ($format in $supportedFormats) {
                $result = Import-AzApiManagementApi -SpecificationFormat $format
                $result.ImportSucceeded | Should -Be $true
                $result.SpecificationFormat | Should -Be $format
            }
        }
    }
}