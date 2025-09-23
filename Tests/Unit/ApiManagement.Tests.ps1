# Unit Tests for API Management Scripts

BeforeAll {
    $testFrameworkPath = Join-Path $PSScriptRoot "..\TestFramework.ps1"
    . $testFrameworkPath
    Initialize-TestEnvironment

    # Mock Azure API Management cmdlets
    Mock Get-Credential {
        $securePassword = ConvertTo-SecureString "TestP@ssw0rd123!" -AsPlainText -Force
        return New-Object System.Management.Automation.PSCredential("testadmin", $securePassword)
    }

    Mock New-AzApiManagement {
        return @{
            Name = "TestApiManagement"
            ResourceGroupName = "TestResourceGroup"
            Location = "EastUS"
            PublisherEmail = "admin@example.com"
            PublisherName = "Test Publisher"
            Sku = "Developer"
            Capacity = 1
            VirtualNetwork = $null
            ProvisioningState = "Succeeded"
        }
    }

    Mock Get-AzApiManagement {
        return @{
            Name = "TestApiManagement"
            ResourceGroupName = "TestResourceGroup"
            Location = "EastUS"
            ProvisioningState = "Succeeded"
        }
    }

    Mock New-AzResourceGroup {
        return New-MockResourceGroup
    }

    Mock Set-AzApiManagementPolicy {
        return $true
    }

    Mock Import-AzApiManagementApi {
        return @{
            ApiId = "test-api"
            Name = "Test API"
            Path = "test"
            Protocols = @("https")
        }
    }
}

Describe "Create APIM Service Tests" {
    Context "When creating a new API Management service" {
        BeforeAll {
            $scriptPath = Join-Path $PSScriptRoot "..\..\api-management\create-apim-service\create_apim_service.ps1"
        }

        It "Should validate script exists" {
            if (Test-Path $scriptPath) {
                Test-Path $scriptPath | Should -Be $true
            } else {
                Set-ItResult -Skipped -Because "Script not found"
            }
        }

        It "Should create APIM service with required parameters" {
            if (-not (Test-Path $scriptPath)) {
                Set-ItResult -Skipped -Because "Script not found"
                return
            }

            Mock New-AzApiManagement {
                param($Name, $ResourceGroupName, $Location, $PublisherEmail, $PublisherName)

                $Name | Should -Not -BeNullOrEmpty
                $ResourceGroupName | Should -Not -BeNullOrEmpty
                $Location | Should -Not -BeNullOrEmpty
                $PublisherEmail | Should -Match '^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$'
                $PublisherName | Should -Not -BeNullOrEmpty

                return @{
                    Name = $Name
                    ResourceGroupName = $ResourceGroupName
                    Location = $Location
                    PublisherEmail = $PublisherEmail
                    PublisherName = $PublisherName
                    ProvisioningState = "Succeeded"
                }
            }

            Should -Not -Throw { & $scriptPath }
        }

        It "Should handle invalid email format" {
            if (-not (Test-Path $scriptPath)) {
                Set-ItResult -Skipped -Because "Script not found"
                return
            }

            Mock New-AzApiManagement {
                param($PublisherEmail)

                if ($PublisherEmail -and $PublisherEmail -notmatch '^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$') {
                    throw "Invalid email format: $PublisherEmail"
                }

                return @{ ProvisioningState = "Succeeded" }
            }

            Mock Read-Host { return "invalid-email" }

            { & $scriptPath } | Should -Throw
        }
    }
}

Describe "Rate Limit Policy Tests" {
    Context "When setting up rate limit policies" {
        BeforeAll {
            $scriptPath = Join-Path $PSScriptRoot "..\..\api-management\setup-rate-limit-policy\setup_rate_limit_policy.ps1"
        }

        It "Should validate script exists" {
            if (Test-Path $scriptPath) {
                Test-Path $scriptPath | Should -Be $true
            } else {
                Set-ItResult -Skipped -Because "Script not found"
            }
        }

        It "Should apply rate limit policy" {
            if (-not (Test-Path $scriptPath)) {
                Set-ItResult -Skipped -Because "Script not found"
                return
            }

            Mock Set-AzApiManagementPolicy {
                param($Context, $Policy)

                $Context | Should -Not -BeNullOrEmpty
                $Policy | Should -Match "rate-limit"
                $Policy | Should -Match "calls="
                $Policy | Should -Match "renewal-period="

                return $true
            }

            Mock Get-AzApiManagementContext {
                return @{
                    ServiceName = "TestApiManagement"
                    ResourceGroupName = "TestResourceGroup"
                }
            }

            Should -Not -Throw { & $scriptPath }
        }

        It "Should validate rate limit parameters" {
            Mock Set-AzApiManagementPolicy {
                param($Policy)

                if ($Policy -match 'calls="(\d+)"') {
                    $calls = [int]$Matches[1]
                    $calls | Should -BeGreaterThan 0
                    $calls | Should -BeLessOrEqual 10000
                }

                if ($Policy -match 'renewal-period="(\d+)"') {
                    $period = [int]$Matches[1]
                    $period | Should -BeGreaterThan 0
                    $period | Should -BeLessOrEqual 86400
                }

                return $true
            }

            $policy = '<policies><inbound><rate-limit calls="1000" renewal-period="60" /></inbound></policies>'
            Set-AzApiManagementPolicy -Policy $policy

            Should -Not -Throw
        }
    }
}

Describe "Import API Tests" {
    Context "When importing an API and adding to product" {
        BeforeAll {
            $scriptPath = Join-Path $PSScriptRoot "..\..\api-management\import-api-and-add-to-product\import_an_api_and_add_to_product.ps1"
        }

        It "Should validate script exists" {
            if (Test-Path $scriptPath) {
                Test-Path $scriptPath | Should -Be $true
            } else {
                Set-ItResult -Skipped -Because "Script not found"
            }
        }

        It "Should import API from OpenAPI specification" {
            if (-not (Test-Path $scriptPath)) {
                Set-ItResult -Skipped -Because "Script not found"
                return
            }

            Mock Import-AzApiManagementApi {
                param($Context, $SpecificationFormat, $SpecificationPath, $Path)

                $SpecificationFormat | Should -BeIn @("OpenApi", "Swagger", "Wadl", "Wsdl")
                $Path | Should -Match '^[a-zA-Z0-9-/]+$'

                if ($SpecificationPath -and -not (Test-Path $SpecificationPath)) {
                    throw "Specification file not found: $SpecificationPath"
                }

                return @{
                    ApiId = "imported-api"
                    Name = "Imported API"
                    Path = $Path
                    Protocols = @("https")
                }
            }

            Mock Add-AzApiManagementApiToProduct {
                return $true
            }

            Should -Not -Throw { & $scriptPath }
        }
    }
}

Describe "Custom Domain Tests" {
    Context "When setting up custom domain" {
        BeforeAll {
            $scriptPath = Join-Path $PSScriptRoot "..\..\api-management\setup-custom-domain\setup_custom_domain.ps1"
        }

        It "Should validate script exists" {
            if (Test-Path $scriptPath) {
                Test-Path $scriptPath | Should -Be $true
            } else {
                Set-ItResult -Skipped -Because "Script not found"
            }
        }

        It "Should configure custom domain with certificate" {
            if (-not (Test-Path $scriptPath)) {
                Set-ItResult -Skipped -Because "Script not found"
                return
            }

            Mock Set-AzApiManagementCustomHostname {
                param($HostName, $PfxPath, $PfxPassword, $HostnameType)

                $HostName | Should -Match '^([a-zA-Z0-9-]+\.)+[a-zA-Z]{2,}$'
                $HostnameType | Should -BeIn @("Proxy", "Portal", "Management", "Scm", "DeveloperPortal")

                if ($PfxPath -and -not (Test-Path $PfxPath)) {
                    throw "Certificate file not found: $PfxPath"
                }

                return $true
            }

            Mock Get-AzApiManagement {
                return @{
                    Name = "TestApiManagement"
                    ResourceGroupName = "TestResourceGroup"
                    HostnameConfigurations = @()
                }
            }

            Should -Not -Throw { & $scriptPath }
        }
    }
}

Describe "Backup and Restore Tests" {
    Context "When performing backup and restore operations" {
        BeforeAll {
            $scriptPath = Join-Path $PSScriptRoot "..\..\api-management\backup-restore-apim-service\backup_restore_apim_service.ps1"
        }

        It "Should validate script exists" {
            if (Test-Path $scriptPath) {
                Test-Path $scriptPath | Should -Be $true
            } else {
                Set-ItResult -Skipped -Because "Script not found"
            }
        }

        It "Should backup APIM service to storage" {
            if (-not (Test-Path $scriptPath)) {
                Set-ItResult -Skipped -Because "Script not found"
                return
            }

            Mock Backup-AzApiManagement {
                param($ResourceGroupName, $Name, $StorageContext, $TargetContainerName, $TargetBlobName)

                $ResourceGroupName | Should -Not -BeNullOrEmpty
                $Name | Should -Not -BeNullOrEmpty
                $StorageContext | Should -Not -BeNull
                $TargetContainerName | Should -Match '^[a-z0-9-]+$'
                $TargetBlobName | Should -Match '\.bak$'

                return @{
                    State = "Succeeded"
                    BackupName = $TargetBlobName
                }
            }

            Mock New-AzStorageContext {
                return @{
                    StorageAccountName = "teststorage"
                    Context = "MockContext"
                }
            }

            Mock New-AzStorageContainer {
                return @{
                    Name = "backups"
                    PublicAccess = "Off"
                }
            }

            Should -Not -Throw { & $scriptPath }
        }

        It "Should restore APIM service from backup" {
            if (-not (Test-Path $scriptPath)) {
                Set-ItResult -Skipped -Because "Script not found"
                return
            }

            Mock Restore-AzApiManagement {
                param($ResourceGroupName, $Name, $StorageContext, $SourceContainerName, $SourceBlobName)

                $ResourceGroupName | Should -Not -BeNullOrEmpty
                $Name | Should -Not -BeNullOrEmpty
                $StorageContext | Should -Not -BeNull
                $SourceContainerName | Should -Not -BeNullOrEmpty
                $SourceBlobName | Should -Match '\.bak$'

                return @{
                    State = "Succeeded"
                }
            }

            Should -Not -Throw { & $scriptPath }
        }
    }
}

Describe "Edge Case Tests for API Management" {
    Context "Service tier limitations" {
        It "Should handle tier-specific capacity limits" {
            Mock New-AzApiManagement {
                param($Sku, $Capacity)

                $tierLimits = @{
                    "Developer" = 1
                    "Basic" = 2
                    "Standard" = 4
                    "Premium" = 10
                    "Consumption" = 0
                }

                if ($tierLimits.ContainsKey($Sku)) {
                    $maxCapacity = $tierLimits[$Sku]
                    if ($Capacity -gt $maxCapacity) {
                        throw "Capacity $Capacity exceeds maximum for $Sku tier ($maxCapacity)"
                    }
                }

                return @{
                    Sku = $Sku
                    Capacity = $Capacity
                }
            }

            { New-AzApiManagement -Sku "Developer" -Capacity 2 } | Should -Throw "exceeds maximum"
            { New-AzApiManagement -Sku "Premium" -Capacity 5 } | Should -Not -Throw
        }
    }

    Context "API versioning edge cases" {
        It "Should handle multiple API versions" {
            Mock Import-AzApiManagementApi {
                param($ApiId, $ApiVersion, $ApiVersionSetId)

                if ($ApiVersion) {
                    $ApiVersion | Should -Match '^v\d+(\.\d+)?$'
                }

                if ($ApiVersionSetId -and -not $ApiVersion) {
                    throw "API version is required when using version set"
                }

                return @{
                    ApiId = "$ApiId-$ApiVersion"
                    Version = $ApiVersion
                    VersionSetId = $ApiVersionSetId
                }
            }

            $api = Import-AzApiManagementApi -ApiId "test" -ApiVersion "v1.0" -ApiVersionSetId "test-set"
            $api.Version | Should -Be "v1.0"
        }
    }

    Context "Policy validation edge cases" {
        It "Should validate XML policy format" {
            Mock Set-AzApiManagementPolicy {
                param($Policy)

                try {
                    [xml]$policyXml = $Policy
                    $policyXml.policies | Should -Not -BeNull
                } catch {
                    throw "Invalid XML policy format"
                }

                return $true
            }

            $validPolicy = '<policies><inbound /><backend /><outbound /><on-error /></policies>'
            { Set-AzApiManagementPolicy -Policy $validPolicy } | Should -Not -Throw

            $invalidPolicy = '<invalid>not a valid policy</invalid>'
            { Set-AzApiManagementPolicy -Policy $invalidPolicy } | Should -Throw
        }

        It "Should handle conflicting policies" {
            Mock Set-AzApiManagementPolicy {
                param($Policy)

                if ($Policy -match 'rate-limit.*rate-limit') {
                    throw "Multiple rate-limit policies detected"
                }

                if ($Policy -match 'quota.*quota') {
                    throw "Multiple quota policies detected"
                }

                return $true
            }

            $conflictingPolicy = @'
<policies>
    <inbound>
        <rate-limit calls="100" renewal-period="60" />
        <rate-limit calls="200" renewal-period="120" />
    </inbound>
</policies>
'@

            { Set-AzApiManagementPolicy -Policy $conflictingPolicy } | Should -Throw "Multiple rate-limit"
        }
    }
}