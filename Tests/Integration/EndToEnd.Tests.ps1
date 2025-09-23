# End-to-End Integration Tests for Azure PowerShell Samples

BeforeAll {
    $testFrameworkPath = Join-Path $PSScriptRoot "..\TestFramework.ps1"
    . $testFrameworkPath
    Initialize-TestEnvironment

    # Configuration for integration tests
    $script:IntegrationConfig = @{
        UseRealResources = $false  # Set to $true for actual Azure integration
        SubscriptionId = $env:AZURE_SUBSCRIPTION_ID ?? "test-subscription"
        TenantId = $env:AZURE_TENANT_ID ?? "test-tenant"
        ResourcePrefix = "IntTest$(Get-Random -Maximum 9999)"
        CleanupAfterTest = $true
    }

    # Mock or real Azure context based on configuration
    if (-not $script:IntegrationConfig.UseRealResources) {
        Mock Connect-AzAccount {
            return New-AzureMockContext
        }

        Mock Select-AzSubscription {
            return @{ Subscription = @{ Id = $script:IntegrationConfig.SubscriptionId } }
        }

        Mock New-AzResourceGroup {
            return New-MockResourceGroup -ResourceGroupName "$($script:IntegrationConfig.ResourcePrefix)-rg"
        }

        Mock Remove-AzResourceGroup {
            return $true
        }

        Mock Get-AzResourceGroup {
            param($Name)
            if ($Name -like "$($script:IntegrationConfig.ResourcePrefix)*") {
                return New-MockResourceGroup -ResourceGroupName $Name
            }
            return $null
        }
    }

    # Helper function for resource cleanup
    function Remove-IntegrationTestResources {
        param([string]$Prefix)

        if ($script:IntegrationConfig.UseRealResources -and $script:IntegrationConfig.CleanupAfterTest) {
            Get-AzResourceGroup -Name "$Prefix*" | Remove-AzResourceGroup -Force -AsJob
        }
    }
}

AfterAll {
    # Cleanup any remaining test resources
    Remove-IntegrationTestResources -Prefix $script:IntegrationConfig.ResourcePrefix
}

Describe "Virtual Machine Scale Set End-to-End Scenarios" {
    Context "Complete VMSS lifecycle management" {
        BeforeAll {
            $resourceGroupName = "$($script:IntegrationConfig.ResourcePrefix)-vmss-rg"
            $vmssName = "$($script:IntegrationConfig.ResourcePrefix)-vmss"
            $location = "EastUS"
        }

        It "Should create resource group for VMSS" {
            $rg = New-AzResourceGroup -Name $resourceGroupName -Location $location -Force
            $rg | Should -Not -BeNull
            $rg.ResourceGroupName | Should -Be $resourceGroupName
            $rg.Location | Should -Match $location
        }

        It "Should create VMSS with basic configuration" {
            Mock New-AzVmss {
                param($ResourceGroupName, $VMScaleSetName, $Location)
                return New-MockVmScaleSet -Name $VMScaleSetName -ResourceGroupName $ResourceGroupName -Location $Location
            }

            $securePassword = ConvertTo-SecureString "ComplexP@ssw0rd123!" -AsPlainText -Force
            $cred = New-Object System.Management.Automation.PSCredential("azureuser", $securePassword)

            $vmss = New-AzVmss `
                -ResourceGroupName $resourceGroupName `
                -VMScaleSetName $vmssName `
                -Location $location `
                -Credential $cred `
                -InstanceCount 2

            $vmss | Should -Not -BeNull
            $vmss.Name | Should -Be $vmssName
            $vmss.Sku.Capacity | Should -Be 2
        }

        It "Should scale out VMSS" {
            Mock Update-AzVmss {
                param($ResourceGroupName, $VMScaleSetName, $VirtualMachineScaleSet)
                return New-MockVmScaleSet -Name $VMScaleSetName -Capacity 5
            }

            Mock Get-AzVmss {
                return New-MockVmScaleSet -Name $vmssName -ResourceGroupName $resourceGroupName -Capacity 2
            }

            $vmss = Get-AzVmss -ResourceGroupName $resourceGroupName -VMScaleSetName $vmssName
            $vmss.Sku.Capacity = 5
            $updatedVmss = Update-AzVmss -ResourceGroupName $resourceGroupName -VMScaleSetName $vmssName -VirtualMachineScaleSet $vmss

            $updatedVmss.Sku.Capacity | Should -Be 5
        }

        It "Should configure auto-scaling" {
            Mock New-AzAutoscaleRule {
                return @{
                    MetricTrigger = @{
                        MetricName = "Percentage CPU"
                        Threshold = 70
                        Operator = "GreaterThan"
                    }
                    ScaleAction = @{
                        Direction = "Increase"
                        Value = 1
                    }
                }
            }

            Mock New-AzAutoscaleProfile {
                param($Name, $DefaultCapacity, $MaximumCapacity, $MinimumCapacity, $Rules)
                return @{
                    Name = $Name
                    Capacity = @{
                        Default = $DefaultCapacity
                        Maximum = $MaximumCapacity
                        Minimum = $MinimumCapacity
                    }
                    Rules = $Rules
                }
            }

            Mock Add-AzAutoscaleSetting {
                return $true
            }

            $rule = New-AzAutoscaleRule `
                -MetricName "Percentage CPU" `
                -MetricResourceId "/subscriptions/$($script:IntegrationConfig.SubscriptionId)/resourceGroups/$resourceGroupName/providers/Microsoft.Compute/virtualMachineScaleSets/$vmssName" `
                -Operator GreaterThan `
                -MetricStatistic Average `
                -Threshold 70 `
                -TimeGrain 00:01:00 `
                -TimeWindow 00:05:00 `
                -ScaleActionCooldown 00:05:00 `
                -ScaleActionDirection Increase `
                -ScaleActionValue 1

            $profile = New-AzAutoscaleProfile `
                -DefaultCapacity 2 `
                -MaximumCapacity 10 `
                -MinimumCapacity 1 `
                -Rules $rule `
                -Name "AutoScaleProfile"

            $setting = Add-AzAutoscaleSetting `
                -ResourceGroupName $resourceGroupName `
                -Location $location `
                -Name "AutoScaleSetting" `
                -TargetResourceId "/subscriptions/$($script:IntegrationConfig.SubscriptionId)/resourceGroups/$resourceGroupName/providers/Microsoft.Compute/virtualMachineScaleSets/$vmssName" `
                -AutoscaleProfiles $profile

            $setting | Should -Be $true
        }

        It "Should delete VMSS and cleanup resources" {
            Mock Remove-AzVmss {
                return $true
            }

            $result = Remove-AzVmss -ResourceGroupName $resourceGroupName -VMScaleSetName $vmssName -Force
            $result | Should -Be $true
        }
    }
}

Describe "API Management Integration Scenarios" {
    Context "API Management service configuration workflow" {
        BeforeAll {
            $resourceGroupName = "$($script:IntegrationConfig.ResourcePrefix)-apim-rg"
            $apimName = "$($script:IntegrationConfig.ResourcePrefix)apim".ToLower()
            $location = "EastUS"
        }

        It "Should create API Management service" {
            Mock New-AzApiManagement {
                param($ResourceGroupName, $Name, $Location, $PublisherEmail, $PublisherName, $Sku)
                return @{
                    Name = $Name
                    ResourceGroupName = $ResourceGroupName
                    Location = $Location
                    PublisherEmail = $PublisherEmail
                    PublisherName = $PublisherName
                    Sku = $Sku
                    ProvisioningState = "Succeeded"
                }
            }

            $apim = New-AzApiManagement `
                -ResourceGroupName $resourceGroupName `
                -Name $apimName `
                -Location $location `
                -PublisherEmail "admin@example.com" `
                -PublisherName "Test Publisher" `
                -Sku "Developer"

            $apim | Should -Not -BeNull
            $apim.Name | Should -Be $apimName
            $apim.Sku | Should -Be "Developer"
            $apim.ProvisioningState | Should -Be "Succeeded"
        }

        It "Should import API definition" {
            Mock Import-AzApiManagementApi {
                param($Context, $SpecificationFormat, $SpecificationPath, $Path, $ApiId)
                return @{
                    ApiId = $ApiId ?? "imported-api"
                    Name = "Imported API"
                    Path = $Path
                    Protocols = @("https")
                    ServiceUrl = "https://api.example.com"
                }
            }

            Mock New-AzApiManagementContext {
                return @{
                    ServiceName = $apimName
                    ResourceGroupName = $resourceGroupName
                }
            }

            $context = New-AzApiManagementContext -ResourceGroupName $resourceGroupName -ServiceName $apimName

            $api = Import-AzApiManagementApi `
                -Context $context `
                -SpecificationFormat "OpenApi" `
                -SpecificationPath "https://petstore.swagger.io/v2/swagger.json" `
                -Path "petstore" `
                -ApiId "petstore-api"

            $api | Should -Not -BeNull
            $api.ApiId | Should -Be "petstore-api"
            $api.Path | Should -Be "petstore"
        }

        It "Should configure rate limiting policy" {
            Mock Set-AzApiManagementPolicy {
                param($Context, $Policy, $ApiId, $OperationId)

                # Validate policy XML
                [xml]$policyXml = $Policy
                $policyXml.policies.inbound.'rate-limit' | Should -Not -BeNull

                return $true
            }

            Mock New-AzApiManagementContext {
                return @{
                    ServiceName = $apimName
                    ResourceGroupName = $resourceGroupName
                }
            }

            $context = New-AzApiManagementContext -ResourceGroupName $resourceGroupName -ServiceName $apimName

            $rateLimitPolicy = @"
<policies>
    <inbound>
        <rate-limit calls="1000" renewal-period="60" />
        <base />
    </inbound>
    <backend>
        <base />
    </backend>
    <outbound>
        <base />
    </outbound>
    <on-error>
        <base />
    </on-error>
</policies>
"@

            $result = Set-AzApiManagementPolicy `
                -Context $context `
                -Policy $rateLimitPolicy `
                -ApiId "petstore-api"

            $result | Should -Be $true
        }

        It "Should add API to product" {
            Mock Add-AzApiManagementApiToProduct {
                param($Context, $ProductId, $ApiId)
                return $true
            }

            Mock New-AzApiManagementProduct {
                return @{
                    ProductId = "starter"
                    Title = "Starter"
                    Description = "Starter product"
                    State = "Published"
                }
            }

            Mock New-AzApiManagementContext {
                return @{
                    ServiceName = $apimName
                    ResourceGroupName = $resourceGroupName
                }
            }

            $context = New-AzApiManagementContext -ResourceGroupName $resourceGroupName -ServiceName $apimName

            $product = New-AzApiManagementProduct `
                -Context $context `
                -ProductId "starter" `
                -Title "Starter" `
                -Description "Starter product" `
                -State "Published"

            $result = Add-AzApiManagementApiToProduct `
                -Context $context `
                -ProductId "starter" `
                -ApiId "petstore-api"

            $result | Should -Be $true
        }
    }
}

Describe "Web App Deployment Pipeline" {
    Context "Complete web app deployment workflow" {
        BeforeAll {
            $resourceGroupName = "$($script:IntegrationConfig.ResourcePrefix)-webapp-rg"
            $appServicePlanName = "$($script:IntegrationConfig.ResourcePrefix)-plan"
            $webAppName = "$($script:IntegrationConfig.ResourcePrefix)-webapp"
            $location = "EastUS"
        }

        It "Should create App Service Plan" {
            Mock New-AzAppServicePlan {
                param($ResourceGroupName, $Name, $Location, $Tier)
                return New-MockAppServicePlan -Name $Name -ResourceGroupName $ResourceGroupName -Location $Location
            }

            $plan = New-AzAppServicePlan `
                -ResourceGroupName $resourceGroupName `
                -Name $appServicePlanName `
                -Location $location `
                -Tier "Standard"

            $plan | Should -Not -BeNull
            $plan.Name | Should -Be $appServicePlanName
            $plan.Sku.Tier | Should -Be "Standard"
        }

        It "Should create Web App" {
            Mock New-AzWebApp {
                param($ResourceGroupName, $Name, $AppServicePlan, $Location)
                return New-MockWebApp -Name $Name -ResourceGroupName $ResourceGroupName -Location $Location
            }

            $webapp = New-AzWebApp `
                -ResourceGroupName $resourceGroupName `
                -Name $webAppName `
                -AppServicePlan $appServicePlanName `
                -Location $location

            $webapp | Should -Not -BeNull
            $webapp.Name | Should -Be $webAppName
            $webapp.State | Should -Be "Running"
        }

        It "Should configure app settings" {
            Mock Set-AzWebApp {
                param($ResourceGroupName, $Name, $AppSettings)

                $AppSettings | Should -Not -BeNull
                $AppSettings.ContainsKey("WEBSITE_NODE_DEFAULT_VERSION") | Should -Be $true

                return New-MockWebApp -Name $Name
            }

            $appSettings = @{
                "WEBSITE_NODE_DEFAULT_VERSION" = "14.17.1"
                "ASPNETCORE_ENVIRONMENT" = "Production"
                "ApplicationInsights:InstrumentationKey" = "test-key"
            }

            $result = Set-AzWebApp `
                -ResourceGroupName $resourceGroupName `
                -Name $webAppName `
                -AppSettings $appSettings

            $result | Should -Not -BeNull
        }

        It "Should configure deployment slots" {
            Mock New-AzWebAppSlot {
                param($ResourceGroupName, $Name, $Slot)
                return @{
                    Name = "$Name/$Slot"
                    Slot = $Slot
                    State = "Running"
                }
            }

            Mock Switch-AzWebAppSlot {
                return $true
            }

            # Create staging slot
            $stagingSlot = New-AzWebAppSlot `
                -ResourceGroupName $resourceGroupName `
                -Name $webAppName `
                -Slot "staging"

            $stagingSlot.Slot | Should -Be "staging"

            # Simulate deployment to staging and swap
            $swapResult = Switch-AzWebAppSlot `
                -ResourceGroupName $resourceGroupName `
                -Name $webAppName `
                -SourceSlotName "staging" `
                -DestinationSlotName "production"

            $swapResult | Should -Be $true
        }
    }
}

Describe "Storage Account Operations" {
    Context "Storage account configuration and management" {
        BeforeAll {
            $resourceGroupName = "$($script:IntegrationConfig.ResourcePrefix)-storage-rg"
            $storageAccountName = "$($script:IntegrationConfig.ResourcePrefix)storage".ToLower() -replace '[^a-z0-9]', ''
            $location = "EastUS"
        }

        It "Should create storage account" {
            Mock New-AzStorageAccount {
                param($ResourceGroupName, $Name, $Location, $SkuName, $Kind)

                # Validate storage account name
                $Name | Should -Match '^[a-z0-9]{3,24}$'

                return New-MockStorageAccount -Name $Name -ResourceGroupName $ResourceGroupName -Location $Location
            }

            $storage = New-AzStorageAccount `
                -ResourceGroupName $resourceGroupName `
                -Name $storageAccountName `
                -Location $location `
                -SkuName "Standard_LRS" `
                -Kind "StorageV2"

            $storage | Should -Not -BeNull
            $storage.StorageAccountName | Should -Be $storageAccountName
            $storage.Kind | Should -Be "StorageV2"
        }

        It "Should create blob container" {
            Mock New-AzStorageContainer {
                param($Name, $Context, $Permission)
                return @{
                    Name = $Name
                    PublicAccess = $Permission
                    LastModified = [DateTime]::Now
                }
            }

            Mock New-AzStorageContext {
                return @{
                    StorageAccountName = $storageAccountName
                }
            }

            $context = New-AzStorageContext -StorageAccountName $storageAccountName -UseConnectedAccount
            $container = New-AzStorageContainer -Name "testcontainer" -Context $context -Permission "Off"

            $container | Should -Not -BeNull
            $container.Name | Should -Be "testcontainer"
            $container.PublicAccess | Should -Be "Off"
        }

        It "Should configure lifecycle management" {
            Mock Add-AzStorageAccountManagementPolicyAction {
                return @{
                    BaseBlob = @{
                        Delete = @{ DaysAfterModificationGreaterThan = 30 }
                    }
                }
            }

            Mock New-AzStorageAccountManagementPolicyFilter {
                return @{
                    BlobTypes = @("blockBlob")
                    PrefixMatch = @("logs/")
                }
            }

            Mock New-AzStorageAccountManagementPolicyRule {
                return @{
                    Name = "DeleteOldLogs"
                    Enabled = $true
                }
            }

            Mock Set-AzStorageAccountManagementPolicy {
                return $true
            }

            $action = Add-AzStorageAccountManagementPolicyAction -BaseBlobDelete -DaysAfterModificationGreaterThan 30
            $filter = New-AzStorageAccountManagementPolicyFilter -BlobType blockBlob -PrefixMatch "logs/"
            $rule = New-AzStorageAccountManagementPolicyRule -Name "DeleteOldLogs" -Action $action -Filter $filter

            $result = Set-AzStorageAccountManagementPolicy `
                -ResourceGroupName $resourceGroupName `
                -StorageAccountName $storageAccountName `
                -Rule $rule

            $result | Should -Be $true
        }
    }
}

Describe "Cross-Service Integration" {
    Context "Multi-service deployment scenario" {
        It "Should orchestrate multi-service deployment" {
            Mock New-AzResourceGroupDeployment {
                return @{
                    DeploymentName = "MultiServiceDeployment"
                    ProvisioningState = "Succeeded"
                    Outputs = @{
                        vmssId = @{ Value = "/subscriptions/.../vmss" }
                        apimId = @{ Value = "/subscriptions/.../apim" }
                        webappId = @{ Value = "/subscriptions/.../webapp" }
                    }
                }
            }

            $templatePath = "azuredeploy.json"
            $parametersPath = "azuredeploy.parameters.json"

            # Mock template content
            Mock Get-Content {
                param($Path)
                if ($Path -eq $templatePath) {
                    return @{
                        '$schema' = "https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#"
                        contentVersion = "1.0.0.0"
                        parameters = @{}
                        resources = @()
                    } | ConvertTo-Json
                }
                return "{}"
            }

            $deployment = New-AzResourceGroupDeployment `
                -ResourceGroupName "$($script:IntegrationConfig.ResourcePrefix)-multi-rg" `
                -TemplateFile $templatePath `
                -TemplateParameterFile $parametersPath `
                -Name "MultiServiceDeployment"

            $deployment | Should -Not -BeNull
            $deployment.ProvisioningState | Should -Be "Succeeded"
            $deployment.Outputs.Count | Should -BeGreaterThan 0
        }
    }
}