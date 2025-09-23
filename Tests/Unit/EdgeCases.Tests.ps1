# Edge Case Tests for Azure PowerShell Samples

BeforeAll {
    $testFrameworkPath = Join-Path $PSScriptRoot "..\TestFramework.ps1"
    . $testFrameworkPath
    Initialize-TestEnvironment
}

Describe "Input Validation Edge Cases" {
    Context "Resource naming constraints" {
        It "Should validate storage account name constraints" {
            Mock New-AzStorageAccount {
                param($Name)

                # Storage account name must be 3-24 characters, lowercase letters and numbers only
                if ($Name -notmatch '^[a-z0-9]{3,24}$') {
                    throw "Storage account name '$Name' is invalid. Must be 3-24 characters, lowercase letters and numbers only."
                }

                if ($Name -match '--') {
                    throw "Storage account name cannot contain consecutive hyphens"
                }

                return New-MockStorageAccount -Name $Name
            }

            # Valid names
            { New-AzStorageAccount -Name "validstorage123" } | Should -Not -Throw
            { New-AzStorageAccount -Name "abc" } | Should -Not -Throw
            { New-AzStorageAccount -Name "a1b2c3d4e5f6g7h8i9j0k1l2" } | Should -Not -Throw

            # Invalid names
            { New-AzStorageAccount -Name "ab" } | Should -Throw "invalid"
            { New-AzStorageAccount -Name "InvalidStorage" } | Should -Throw "invalid"
            { New-AzStorageAccount -Name "invalid-storage" } | Should -Throw "invalid"
            { New-AzStorageAccount -Name "invalid storage" } | Should -Throw "invalid"
            { New-AzStorageAccount -Name "a1b2c3d4e5f6g7h8i9j0k1l2m3" } | Should -Throw "invalid"
        }

        It "Should validate resource group name constraints" {
            Mock New-AzResourceGroup {
                param($Name)

                # Resource group names can be up to 90 characters
                if ($Name.Length -gt 90) {
                    throw "Resource group name cannot exceed 90 characters"
                }

                # Must match pattern
                if ($Name -notmatch '^[-\w\._\(\)]+$') {
                    throw "Resource group name contains invalid characters"
                }

                # Cannot end with period
                if ($Name -match '\.$') {
                    throw "Resource group name cannot end with a period"
                }

                return New-MockResourceGroup -ResourceGroupName $Name
            }

            # Valid names
            { New-AzResourceGroup -Name "ValidResourceGroup" } | Should -Not -Throw
            { New-AzResourceGroup -Name "valid-rg-123" } | Should -Not -Throw
            { New-AzResourceGroup -Name "valid.rg" } | Should -Not -Throw
            { New-AzResourceGroup -Name "valid_rg" } | Should -Not -Throw
            { New-AzResourceGroup -Name "valid(rg)" } | Should -Not -Throw

            # Invalid names
            { New-AzResourceGroup -Name ("a" * 91) } | Should -Throw "cannot exceed 90"
            { New-AzResourceGroup -Name "invalid rg" } | Should -Throw "invalid characters"
            { New-AzResourceGroup -Name "invalid@rg" } | Should -Throw "invalid characters"
            { New-AzResourceGroup -Name "invalid." } | Should -Throw "cannot end with a period"
        }

        It "Should validate VM name constraints" {
            Mock New-AzVM {
                param($Name)

                # Windows VM names: 1-15 characters
                # Linux VM names: 1-64 characters
                if ($Name.Length -eq 0 -or $Name.Length -gt 64) {
                    throw "VM name must be between 1 and 64 characters"
                }

                # Must start with letter or number
                if ($Name -notmatch '^[a-zA-Z0-9]') {
                    throw "VM name must start with a letter or number"
                }

                # Can contain letters, numbers, hyphens, underscores
                if ($Name -notmatch '^[a-zA-Z0-9\-_]+$') {
                    throw "VM name contains invalid characters"
                }

                return New-MockVirtualMachine -Name $Name
            }

            # Valid names
            { New-AzVM -Name "ValidVM01" } | Should -Not -Throw
            { New-AzVM -Name "vm-test-01" } | Should -Not -Throw
            { New-AzVM -Name "1vm" } | Should -Not -Throw

            # Invalid names
            { New-AzVM -Name "" } | Should -Throw "must be between"
            { New-AzVM -Name ("a" * 65) } | Should -Throw "must be between"
            { New-AzVM -Name "-invalid" } | Should -Throw "must start with"
            { New-AzVM -Name "invalid vm" } | Should -Throw "invalid characters"
            { New-AzVM -Name "vm@test" } | Should -Throw "invalid characters"
        }
    }

    Context "Parameter value boundaries" {
        It "Should handle extreme port numbers" {
            Mock New-AzNetworkSecurityRuleConfig {
                param($SourcePortRange, $DestinationPortRange)

                foreach ($port in @($SourcePortRange, $DestinationPortRange)) {
                    if ($port -ne "*") {
                        $portNum = [int]$port
                        if ($portNum -lt 0 -or $portNum -gt 65535) {
                            throw "Port number must be between 0 and 65535"
                        }
                    }
                }

                return @{ SourcePortRange = $SourcePortRange; DestinationPortRange = $DestinationPortRange }
            }

            # Valid ports
            { New-AzNetworkSecurityRuleConfig -SourcePortRange 0 -DestinationPortRange 65535 } | Should -Not -Throw
            { New-AzNetworkSecurityRuleConfig -SourcePortRange "*" -DestinationPortRange 443 } | Should -Not -Throw
            { New-AzNetworkSecurityRuleConfig -SourcePortRange 80 -DestinationPortRange 8080 } | Should -Not -Throw

            # Invalid ports
            { New-AzNetworkSecurityRuleConfig -SourcePortRange -1 -DestinationPortRange 80 } | Should -Throw "between 0 and 65535"
            { New-AzNetworkSecurityRuleConfig -SourcePortRange 80 -DestinationPortRange 65536 } | Should -Throw "between 0 and 65535"
            { New-AzNetworkSecurityRuleConfig -SourcePortRange 70000 -DestinationPortRange 80 } | Should -Throw "between 0 and 65535"
        }

        It "Should handle priority boundaries in rules" {
            Mock New-AzNetworkSecurityRuleConfig {
                param($Priority)

                if ($Priority -lt 100 -or $Priority -gt 4096) {
                    throw "Priority must be between 100 and 4096"
                }

                return @{ Priority = $Priority }
            }

            # Valid priorities
            { New-AzNetworkSecurityRuleConfig -Priority 100 } | Should -Not -Throw
            { New-AzNetworkSecurityRuleConfig -Priority 4096 } | Should -Not -Throw
            { New-AzNetworkSecurityRuleConfig -Priority 2048 } | Should -Not -Throw

            # Invalid priorities
            { New-AzNetworkSecurityRuleConfig -Priority 99 } | Should -Throw "between 100 and 4096"
            { New-AzNetworkSecurityRuleConfig -Priority 4097 } | Should -Throw "between 100 and 4096"
            { New-AzNetworkSecurityRuleConfig -Priority 0 } | Should -Throw "between 100 and 4096"
        }

        It "Should handle disk size boundaries" {
            Mock New-AzDisk {
                param($DiskSizeGB)

                $validSizes = @(1, 2, 4, 8, 16, 32, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 16384, 32767)

                if ($DiskSizeGB -lt 1) {
                    throw "Disk size must be at least 1 GB"
                }

                if ($DiskSizeGB -gt 32767) {
                    throw "Disk size cannot exceed 32767 GB"
                }

                # Premium SSD specific sizes
                if ($DiskSizeGB -notin $validSizes -and $DiskSizeGB -le 4096) {
                    Write-Warning "Non-standard disk size. Will be rounded up to next valid size."
                }

                return @{ DiskSizeGB = $DiskSizeGB }
            }

            # Valid sizes
            { New-AzDisk -DiskSizeGB 128 } | Should -Not -Throw
            { New-AzDisk -DiskSizeGB 1024 } | Should -Not -Throw
            { New-AzDisk -DiskSizeGB 32767 } | Should -Not -Throw

            # Invalid sizes
            { New-AzDisk -DiskSizeGB 0 } | Should -Throw "at least 1 GB"
            { New-AzDisk -DiskSizeGB 32768 } | Should -Throw "cannot exceed"
            { New-AzDisk -DiskSizeGB -100 } | Should -Throw "at least 1 GB"
        }
    }

    Context "Special characters and encoding" {
        It "Should handle special characters in passwords" {
            Mock ConvertTo-SecureString {
                param($String, $AsPlainText, $Force)

                # Validate password complexity
                if ($String.Length -lt 12 -or $String.Length -gt 123) {
                    throw "Password must be between 12 and 123 characters"
                }

                $hasUpper = $String -cmatch '[A-Z]'
                $hasLower = $String -cmatch '[a-z]'
                $hasDigit = $String -match '\d'
                $hasSpecial = $String -match '[^a-zA-Z0-9]'

                $complexity = ($hasUpper, $hasLower, $hasDigit, $hasSpecial | Where-Object { $_ }).Count

                if ($complexity -lt 3) {
                    throw "Password must contain at least 3 of: uppercase, lowercase, digit, special character"
                }

                # Check for forbidden patterns
                if ($String -match '(.)\1{2,}') {
                    throw "Password cannot contain 3 or more repeating characters"
                }

                return [System.Security.SecureString]::new()
            }

            # Valid passwords
            { ConvertTo-SecureString "ValidP@ssw0rd123!" -AsPlainText -Force } | Should -Not -Throw
            { ConvertTo-SecureString 'C0mpl3x!P@$$w0rd#2024' -AsPlainText -Force } | Should -Not -Throw
            { ConvertTo-SecureString "Test123!@#`$%^&*()" -AsPlainText -Force } | Should -Not -Throw

            # Invalid passwords
            { ConvertTo-SecureString "short" -AsPlainText -Force } | Should -Throw "between 12 and 123"
            { ConvertTo-SecureString "simplepassword" -AsPlainText -Force } | Should -Throw "at least 3 of"
            { ConvertTo-SecureString "AAAbbbccc123" -AsPlainText -Force } | Should -Throw "repeating characters"
            { ConvertTo-SecureString ("a" * 124) -AsPlainText -Force } | Should -Throw "between 12 and 123"
        }

        It "Should handle special characters in tags" {
            Mock New-AzTag {
                param($Tag)

                foreach ($key in $Tag.Keys) {
                    # Tag key constraints
                    if ($key.Length -gt 512) {
                        throw "Tag key cannot exceed 512 characters"
                    }

                    if ($key -match '^(microsoft|azure|windows)') {
                        throw "Tag keys cannot start with reserved prefixes"
                    }

                    # Tag value constraints
                    $value = $Tag[$key]
                    if ($value.Length -gt 256) {
                        throw "Tag value cannot exceed 256 characters"
                    }
                }

                return $Tag
            }

            # Valid tags
            $validTags = @{
                "Environment" = "Production"
                "Cost-Center" = "IT-001"
                "Project_Name" = "Azure Migration"
                "Created.By" = "user@example.com"
            }
            { New-AzTag -Tag $validTags } | Should -Not -Throw

            # Invalid tags
            $longKey = @{ ("a" * 513) = "value" }
            { New-AzTag -Tag $longKey } | Should -Throw "cannot exceed 512"

            $longValue = @{ "Key" = ("a" * 257) }
            { New-AzTag -Tag $longValue } | Should -Throw "cannot exceed 256"

            $reservedKey = @{ "microsoft.reserved" = "value" }
            { New-AzTag -Tag $reservedKey } | Should -Throw "reserved prefixes"
        }

        It "Should handle Unicode characters in resource names" {
            Mock New-AzResourceGroup {
                param($Name)

                # Check for non-ASCII characters
                if ($Name -match '[^\x00-\x7F]') {
                    throw "Resource names cannot contain Unicode characters"
                }

                return New-MockResourceGroup -ResourceGroupName $Name
            }

            # Valid ASCII names
            { New-AzResourceGroup -Name "ValidName123" } | Should -Not -Throw
            { New-AzResourceGroup -Name "Test-RG_2024" } | Should -Not -Throw

            # Invalid Unicode names
            { New-AzResourceGroup -Name "Test-РГ-Кириллица" } | Should -Throw "Unicode"
            { New-AzResourceGroup -Name "测试资源组" } | Should -Throw "Unicode"
            { New-AzResourceGroup -Name "Test-RG-😀" } | Should -Throw "Unicode"
        }
    }

    Context "Quota and throttling scenarios" {
        It "Should handle API rate limiting" {
            $callCount = 0
            Mock Invoke-AzRestMethod {
                $script:callCount++

                if ($script:callCount -gt 100) {
                    throw "429: Too Many Requests. Retry after 60 seconds."
                }

                return @{ StatusCode = 200 }
            }

            $results = @()
            $errors = @()

            for ($i = 1; $i -le 105; $i++) {
                try {
                    $results += Invoke-AzRestMethod
                } catch {
                    $errors += $_
                    break
                }
            }

            $results.Count | Should -Be 100
            $errors.Count | Should -Be 1
            $errors[0].Exception.Message | Should -Match "429.*Too Many Requests"
        }

        It "Should handle subscription quota limits" {
            Mock New-AzVM {
                param($VMSize)

                $quotas = @{
                    "Standard_DS1_v2" = 100
                    "Standard_DS2_v2" = 50
                    "Standard_DS3_v2" = 25
                }

                $currentUsage = @{
                    "Standard_DS1_v2" = 100
                    "Standard_DS2_v2" = 49
                    "Standard_DS3_v2" = 0
                }

                if ($quotas.ContainsKey($VMSize)) {
                    if ($currentUsage[$VMSize] -ge $quotas[$VMSize]) {
                        throw "Quota exceeded for VM size $VMSize. Current: $($currentUsage[$VMSize]), Limit: $($quotas[$VMSize])"
                    }
                }

                return New-MockVirtualMachine
            }

            # Should succeed - under quota
            { New-AzVM -VMSize "Standard_DS2_v2" } | Should -Not -Throw
            { New-AzVM -VMSize "Standard_DS3_v2" } | Should -Not -Throw

            # Should fail - quota exceeded
            { New-AzVM -VMSize "Standard_DS1_v2" } | Should -Throw "Quota exceeded"
        }
    }

    Context "Concurrent operations and race conditions" {
        It "Should handle concurrent resource creation" {
            $script:createAttempts = 0
            Mock New-AzResourceGroup {
                param($Name)

                $script:createAttempts++

                # Simulate race condition on 2nd attempt
                if ($script:createAttempts -eq 2) {
                    throw "Resource group '$Name' already exists"
                }

                return New-MockResourceGroup -ResourceGroupName $Name
            }

            # First creation should succeed
            { New-AzResourceGroup -Name "TestRG" } | Should -Not -Throw

            # Concurrent creation should fail
            { New-AzResourceGroup -Name "TestRG" } | Should -Throw "already exists"
        }

        It "Should handle optimistic concurrency control" {
            Mock Update-AzVM {
                param($VM, $ResourceGroupName, $Name)

                if (-not $VM.PSObject.Properties['Etag']) {
                    throw "ETag is required for updates to prevent concurrent modifications"
                }

                $currentEtag = "etag-v2"
                if ($VM.Etag -ne $currentEtag) {
                    throw "Precondition failed: Resource has been modified by another operation"
                }

                return $VM
            }

            $vm = [PSCustomObject]@{
                Name = "TestVM"
                Etag = "etag-v1"
                Location = "EastUS"
            }

            # Should fail with stale ETag
            { Update-AzVM -VM $vm -ResourceGroupName "TestRG" -Name "TestVM" } | Should -Throw "Precondition failed"

            # Should succeed with current ETag
            $vm.Etag = "etag-v2"
            { Update-AzVM -VM $vm -ResourceGroupName "TestRG" -Name "TestVM" } | Should -Not -Throw
        }
    }

    Context "Network and connectivity edge cases" {
        It "Should handle IP address validation" {
            Mock New-AzPublicIpAddress {
                param($IpAddress)

                if ($IpAddress) {
                    # Validate IPv4 format
                    if ($IpAddress -notmatch '^(?:[0-9]{1,3}\.){3}[0-9]{1,3}$') {
                        throw "Invalid IP address format"
                    }

                    # Validate octets
                    $octets = $IpAddress.Split('.')
                    foreach ($octet in $octets) {
                        if ([int]$octet -gt 255) {
                            throw "Invalid IP address: octet exceeds 255"
                        }
                    }

                    # Check for reserved ranges
                    if ($IpAddress -match '^(10\.|172\.1[6-9]\.|172\.2[0-9]\.|172\.3[0-1]\.|192\.168\.)') {
                        throw "Cannot use private IP address for public IP resource"
                    }
                }

                return @{ IpAddress = $IpAddress }
            }

            # Valid public IPs
            { New-AzPublicIpAddress -IpAddress "8.8.8.8" } | Should -Not -Throw
            { New-AzPublicIpAddress -IpAddress "20.0.0.1" } | Should -Not -Throw

            # Invalid IPs
            { New-AzPublicIpAddress -IpAddress "256.1.1.1" } | Should -Throw "exceeds 255"
            { New-AzPublicIpAddress -IpAddress "192.168.1.1" } | Should -Throw "private IP"
            { New-AzPublicIpAddress -IpAddress "not.an.ip.address" } | Should -Throw "Invalid IP"
            { New-AzPublicIpAddress -IpAddress "1.2.3" } | Should -Throw "Invalid IP"
        }

        It "Should handle subnet mask validation" {
            Mock New-AzVirtualNetworkSubnetConfig {
                param($AddressPrefix)

                if ($AddressPrefix -notmatch '^([0-9]{1,3}\.){3}[0-9]{1,3}/[0-9]{1,2}$') {
                    throw "Invalid CIDR format"
                }

                $parts = $AddressPrefix.Split('/')
                $mask = [int]$parts[1]

                if ($mask -lt 8 -or $mask -gt 32) {
                    throw "Subnet mask must be between /8 and /32"
                }

                # Azure specific: subnets must be at least /29
                if ($mask -gt 29) {
                    throw "Azure subnets must be /29 or larger"
                }

                return @{ AddressPrefix = $AddressPrefix }
            }

            # Valid subnets
            { New-AzVirtualNetworkSubnetConfig -AddressPrefix "10.0.0.0/24" } | Should -Not -Throw
            { New-AzVirtualNetworkSubnetConfig -AddressPrefix "172.16.0.0/12" } | Should -Not -Throw
            { New-AzVirtualNetworkSubnetConfig -AddressPrefix "192.168.1.0/29" } | Should -Not -Throw

            # Invalid subnets
            { New-AzVirtualNetworkSubnetConfig -AddressPrefix "10.0.0.0/33" } | Should -Throw "between /8 and /32"
            { New-AzVirtualNetworkSubnetConfig -AddressPrefix "10.0.0.0/30" } | Should -Throw "must be /29 or larger"
            { New-AzVirtualNetworkSubnetConfig -AddressPrefix "10.0.0.0" } | Should -Throw "Invalid CIDR"
        }
    }
}